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
    private var playbackGeneration = UUID()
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

    @Published public private(set) var currentAudioURL: URL?
    @Published public private(set) var playbackVolume: Double = 1
    @Published public private(set) var playbackError: String?

    public func playLocalAudio(url: URL, title: String) {
        do {
            let file = try AVAudioFile(forReading: url)
            guard file.length > 0, file.processingFormat.sampleRate > 0 else {
                playbackError = "This audio file contains no playable samples."
                return
            }
            if !engine.isRunning { try engine.start() }
            playerNode.stop()
            audioFile = file
            currentAudioURL = url
            currentAudioTitle = title
            currentAudioDuration = Double(file.length) / file.processingFormat.sampleRate
            playbackError = nil
            scheduleAudio(from: 0, play: true)
            startProgressTimer()
        } catch {
            playbackError = error.localizedDescription
            logger.error("Audio", "Could not open audio: \(error.localizedDescription)")
        }
    }

    public func adjustPlaybackVolume(by delta: Double) {
        setPlaybackVolume(playbackVolume + delta)
    }

    public func setPlaybackVolume(_ volume: Double) {
        guard volume.isFinite else { return }
        playbackVolume = min(max(volume, 0), 1)
        playerNode.volume = Float(playbackVolume)
    }

    public func seekAudio(to seconds: Double) {
        guard seconds.isFinite, audioFile != nil else { return }
        scheduleAudio(from: max(0, min(seconds, currentAudioDuration)), play: isPlayingLocalAudio)
    }

    public func togglePlayPause() {
        guard audioFile != nil else { return }
        if isPlayingLocalAudio {
            playerNode.pause()
            isPlayingLocalAudio = false
        } else {
            do {
                if !engine.isRunning { try engine.start() }
                if currentAudioTime >= currentAudioDuration {
                    scheduleAudio(from: 0, play: true)
                } else {
                    playerNode.play()
                    isPlayingLocalAudio = true
                }
                playbackError = nil
                startProgressTimer()
            } catch {
                playbackError = error.localizedDescription
            }
        }
        updateNowPlaying(title: currentAudioTitle, duration: currentAudioDuration,
                         elapsed: currentAudioTime, rate: isPlayingLocalAudio ? 1 : 0)
    }

    public func stopLocalAudio() {
        playbackGeneration = UUID()
        playerNode.stop()
        progressTimer?.invalidate()
        progressTimer = nil
        audioFile = nil
        currentAudioURL = nil
        isPlayingLocalAudio = false
        currentAudioTime = 0
        currentAudioDuration = 0
        currentAudioTitle = "No Track Selected"
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private func scheduleAudio(from seconds: Double, play: Bool) {
        guard let file = audioFile else { return }
        let rate = file.processingFormat.sampleRate
        let start = seconds >= currentAudioDuration ? file.length : AVAudioFramePosition(seconds * rate)
        let remaining = file.length - start
        playbackGeneration = UUID()
        let generation = playbackGeneration
        playerNode.stop()
        currentAudioTime = Double(start) / rate
        seekOffset = currentAudioTime
        isPlayingLocalAudio = play && remaining > 0
        let finished: @Sendable (AVAudioPlayerNodeCompletionCallbackType) -> Void = { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.playbackGeneration == generation else { return }
                self.currentAudioTime = self.currentAudioDuration
                self.isPlayingLocalAudio = false
                self.updateNowPlaying(title: self.currentAudioTitle, duration: self.currentAudioDuration,
                                      elapsed: self.currentAudioDuration, rate: 0)
            }
        }
        if start == 0 {
            playerNode.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack, completionHandler: finished)
        } else if remaining > 0 {
            playerNode.scheduleSegment(file, startingFrame: start,
                                       frameCount: AVAudioFrameCount(min(remaining, AVAudioFramePosition(UInt32.max))),
                                       at: nil, completionCallbackType: .dataPlayedBack, completionHandler: finished)
        }
        if isPlayingLocalAudio { playerNode.play() }
        updateNowPlaying(title: currentAudioTitle, duration: currentAudioDuration,
                         elapsed: currentAudioTime, rate: isPlayingLocalAudio ? 1 : 0)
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
