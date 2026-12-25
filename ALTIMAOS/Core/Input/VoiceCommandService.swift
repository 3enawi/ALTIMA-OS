import AVFoundation
import Foundation
import Speech

public enum VoiceAction: String {
    case home
    case navigation
    case performance
    case hud
    case cinema
    case music
    case nightMode
    case playPause
    case diagnostics
}

@MainActor
public final class VoiceCommandService: ObservableObject {
    @Published public private(set) var isListening: Bool = false
    @Published public private(set) var lastTranscript: String = ""
    @Published public private(set) var statusMessage: String = "Tap mic to speak"

    public var onAction: ((VoiceAction) -> Void)?

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let logger: DiagnosticLogger

    public init(logger: DiagnosticLogger) {
        self.logger = logger
    }

    public func toggleListening(preferArabic: Bool) {
        if isListening {
            stop()
        } else {
            start(preferArabic: preferArabic)
        }
    }

    public func start(preferArabic: Bool) {
        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard authStatus == .authorized else {
                    self.statusMessage = "Speech permission denied"
                    self.logger.warn("Voice", "Speech recognition unauthorized.")
                    return
                }
                self.beginSession(localeID: preferArabic ? "ar-SA" : "en-US")
            }
        }
    }

    private func beginSession(localeID: String) {
        stop()
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeID)), recognizer.isAvailable else {
            statusMessage = "Recognizer unavailable"
            return
        }
        let engine = AVAudioEngine()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            engine.prepare()
            try engine.start()
        } catch {
            statusMessage = "Audio input error"
            logger.error("Voice", error.localizedDescription)
            return
        }

        audioEngine = engine
        recognitionRequest = request
        isListening = true
        statusMessage = "Listening..."

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    self.lastTranscript = text
                    if result.isFinal {
                        self.interpret(text)
                        self.stop()
                    }
                } else if error != nil {
                    self.stop()
                }
            }
        }

        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if self?.isListening == true {
                self?.interpret(self?.lastTranscript ?? "")
                self?.stop()
            }
        }
    }

    public func stop() {
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        audioEngine = nil
        isListening = false
        if statusMessage == "Listening..." {
            statusMessage = "Tap mic to speak"
        }
    }

    private func interpret(_ raw: String) {
        let lower = raw.lowercased()
        let action: VoiceAction?
        if lower.contains("hud") || lower.contains("زجاج") || lower.contains("انعكاس") {
            action = .hud
        } else if lower.contains("home") || lower.contains("الرئيسية") || lower.contains("رئيسية") {
            action = .home
        } else if lower.contains("map") || lower.contains("nav") || lower.contains("خريطة") || lower.contains("خرائط") || lower.contains("وديني") {
            action = .navigation
        } else if lower.contains("cinema") || lower.contains("movie") || lower.contains("film") || lower.contains("فيلم") || lower.contains("افلام") || lower.contains("سينما") {
            action = .cinema
        } else if lower.contains("music") || lower.contains("audio") || lower.contains("موسيقى") || lower.contains("صوت") {
            action = .music
        } else if lower.contains("night") || lower.contains("ليل") {
            action = .nightMode
        } else if lower.contains("speed") || lower.contains("سرع") || lower.contains("أداء") {
            action = .performance
        } else if lower.contains("play") || lower.contains("pause") || lower.contains("تشغيل") || lower.contains("وقف") {
            action = .playPause
        } else if lower.contains("diag") || lower.contains("تشخيص") {
            action = .diagnostics
        } else {
            action = nil
        }

        if let action {
            statusMessage = "Executed: \(action.rawValue)"
            logger.info("Voice", "Matched command '\(action.rawValue)'")
            onAction?(action)
        } else if !raw.isEmpty {
            statusMessage = "No command matched"
        }
    }
}
