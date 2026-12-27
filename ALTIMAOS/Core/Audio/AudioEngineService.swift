import AudioToolbox
import AVFoundation
import Foundation
import MediaPlayer

public enum AltimaEQPreset: String, CaseIterable, Identifiable {
    case altimaCinemaBass = "Altima Cinema Bass"
    case nightDialogue = "Night Dialogue"
    case balanced = "Balanced"
    case vocalBoost = "Vocal Clarity"

    public var id: String { rawValue }

    public var gains: [Float] {
        switch self {
        case .altimaCinemaBass: return [6.0, 3.0, -1.0, 2.5, 4.0]
        case .nightDialogue:    return [-4.0, -1.0, 4.5, 5.5, 1.0]
        case .balanced:         return [0.0, 0.0, 0.0, 0.0, 0.0]
        case .vocalBoost:       return [-2.0, 0.5, 4.0, 4.5, 2.0]
        }
    }
}

@MainActor
public final class AudioEngineService: ObservableObject, AudioRenderer {
    @Published public private(set) var currentRouteDescription: String = "Unknown"
    @Published public private(set) var isAUXConnected: Bool = false
    @Published public private(set) var isBluetoothAudio: Bool = false
    @Published public private(set) var selectedPreset: AltimaEQPreset = .altimaCinemaBass
    @Published public var bandGains: [Float] = AltimaEQPreset.altimaCinemaBass.gains {
        didSet { applyEQGains() }
    }
    @Published public var limiterEnabled: Bool = true {
        didSet { dynamics.bypass = !limiterEnabled }
    }

    // Local audio file playback via AVAudioEngine
    @Published public private(set) var isPlayingLocalAudio: Bool = false
    @Published public private(set) var currentAudioTitle: String = "No Track Selected"
    @Published public private(set) var currentAudioTime: TimeInterval = 0
    @Published public private(set) var currentAudioDuration: TimeInterval = 0

    public nonisolated static let eqFrequencies: [Float] = [60, 230, 910, 3600, 14000]

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let eq = AVAudioUnitEQ(numberOfBands: 5)
    private let dynamics = AVAudioUnitEffect(
        audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect,
            componentSubType: kAudioUnitSubType_PeakLimiter,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        )
    )
    private var audioFile: AVAudioFile?
    private var progressTimer: Timer?
    private var routeObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var seekOffset: TimeInterval = 0
    private let logger: DiagnosticLogger

    public init(logger: DiagnosticLogger) {
        self.logger = logger
        configureSession(spokenMode: false)
        setupEngineGraph()
        observeAudioSystem()
        refreshRoute()
    }

    deinit {
        progressTimer?.invalidate()
        if let routeObserver { NotificationCenter.default.removeObserver(routeObserver) }
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        engine.stop()
    }

    public func configureSession(spokenMode: Bool) {
        let session = AVAudioSession.sharedInstance()
        do {
            let mode: AVAudioSession.Mode = spokenMode ? .spokenAudio : .moviePlayback
            try session.setCategory(.playback, mode: mode, options: [])
            try session.setActive(true)
        } catch {
            logger.warn("Audio", "AudioSession setup failed: \(error.localizedDescription)")
        }
    }

    private func setupEngineGraph() {
        for i in 0..<5 {
            let band = eq.bands[i]
            band.filterType = .parametric
            band.frequency = Self.eqFrequencies[i]
            band.bandwidth = 1.0
            band.gain = bandGains[i]
            band.bypass = false
        }
        dynamics.bypass = !limiterEnabled

        engine.attach(playerNode)
        engine.attach(eq)
        engine.attach(dynamics)
        engine.connect(playerNode, to: eq, format: nil)
        engine.connect(eq, to: dynamics, format: nil)
        engine.connect(dynamics, to: engine.mainMixerNode, format: nil)
    }

    public func applyPreset(_ preset: AltimaEQPreset) {
        selectedPreset = preset
        bandGains = preset.gains
        configureSession(spokenMode: preset == .nightDialogue)
        logger.info("Audio", "Applied EQ preset: \(preset.rawValue)")
    }

    private func applyEQGains() {
        for i in 0..<min(5, bandGains.count) {
            eq.bands[i].gain = bandGains[i]
        }
    }

    public func refreshRoute() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        guard let first = outputs.first else {
            currentRouteDescription = "No Output"
            isAUXConnected = false
            isBluetoothAudio = false
            return
        }
        switch first.portType {
        case .headphones, .usbAudio, .lineOut:
            currentRouteDescription = "AUX / Wired"
            isAUXConnected = true
            isBluetoothAudio = false
        case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE:
            currentRouteDescription = "Bluetooth (\(first.portName))"
            isAUXConnected = false
            isBluetoothAudio = true
        case .builtInSpeaker:
            currentRouteDescription = "iPad Speaker"
            isAUXConnected = false
            isBluetoothAudio = false
        case .airPlay:
            currentRouteDescription = "AirPlay (\(first.portName))"
            isAUXConnected = false
            isBluetoothAudio = false
        default:
            currentRouteDescription = first.portName
            isAUXConnected = false
            isBluetoothAudio = false
        }
    }

    public func playLocalAudio(url: URL, title: String) {
        do {
            stopLocalAudio()
            let file = try AVAudioFile(forReading: url)
            audioFile = file
            currentAudioTitle = title
            currentAudioDuration = Double(file.length) / file.processingFormat.sampleRate
            seekOffset = 0
            if !engine.isRunning {
                try engine.start()
            }
            playerNode.scheduleFile(file, at: nil)
            playerNode.play()
            isPlayingLocalAudio = true
            startProgressTimer()
            updateNowPlaying(title: title, duration: currentAudioDuration, elapsed: 0, rate: 1.0)
            logger.info("Audio", "Playing local audio: \(title)")
        } catch {
            logger.error("Audio", "Failed to play audio \(title): \(error.localizedDescription)")
        }
    }

    public func adjustPlaybackVolume(by delta: Double) {
        guard delta.isFinite else { return }
        playerNode.volume = Float(min(max(Double(playerNode.volume) + delta, 0), 1))
    }

    public func togglePlayPause() {
        guard audioFile != nil else { return }
        if isPlayingLocalAudio {
            playerNode.pause()
            isPlayingLocalAudio = false
            updateNowPlaying(title: currentAudioTitle, duration: currentAudioDuration, elapsed: currentAudioTime, rate: 0)
        } else {
            if !engine.isRunning { try? engine.start() }
            playerNode.play()
            isPlayingLocalAudio = true
            updateNowPlaying(title: currentAudioTitle, duration: currentAudioDuration, elapsed: currentAudioTime, rate: 1.0)
        }
    }

    public func stopLocalAudio() {
        playerNode.stop()
        progressTimer?.invalidate()
        progressTimer = nil
        isPlayingLocalAudio = false
        currentAudioTime = 0
    }

    private func startProgressTimer() {
        progressTimer?.invalidate()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isPlayingLocalAudio,
                      let nodeTime = self.playerNode.lastRenderTime,
                      let playerTime = self.playerNode.playerTime(forNodeTime: nodeTime) else { return }
                let elapsed = self.seekOffset + Double(playerTime.sampleTime) / playerTime.sampleRate
                self.currentAudioTime = min(max(0, elapsed), self.currentAudioDuration)
            }
        }
    }

    private func updateNowPlaying(title: String, duration: TimeInterval, elapsed: TimeInterval, rate: Float) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: "ALTIMA OS Local Library",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: rate
        ]
    }

    private func observeAudioSystem() {
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshRoute()
                self?.logger.info("Audio", "Audio route changed: \(self?.currentRouteDescription ?? "Unknown")")
            }
        }
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor [weak self] in
                guard let self else { return }
                if typeRaw == AVAudioSession.InterruptionType.began.rawValue, self.isPlayingLocalAudio {
                    self.playerNode.pause()
                    self.isPlayingLocalAudio = false
                    self.logger.info("Audio", "Paused due to system audio interruption.")
                }
            }
        }
    }
}
