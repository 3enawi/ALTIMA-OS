#if canImport(VLCKit)
import SwiftUI
import VLCKit

@MainActor
private final class CinemaCompatibilityEngine: ObservableObject {
    let player = VLCMediaPlayer()
    @Published var position: Double = 0
    @Published var duration: Double = 0
    @Published var isPlaying = false
    @Published var failed = false
    @Published var volume: Double = 1
    @Published var rate: Double = 1
    @Published var fillsScreen = false

    func load(_ url: URL, headers: [String: String]?, lowBandwidth: Bool) -> Bool {
        guard let media = VLCMedia(url: url) else {
            failed = true
            return false
        }
        media.addOption(":network-caching=\(lowBandwidth ? 2000 : 1200)")
        media.addOption(":http-reconnect")
        if let headers {
            for (key, value) in headers {
                let lower = key.lowercased()
                if lower == "referer" || lower == "referrer" {
                    media.addOption(":http-referrer=\(value)")
                } else if lower == "user-agent" {
                    media.addOption(":http-user-agent=\(value)")
                }
            }
        }
        player.media = media
        return true
    }

    func start() {
        player.play()
        player.rate = Float(rate)
    }

    func refresh() {
        position = max(0, Double(player.time.intValue) / 1000)
        isPlaying = player.isPlaying
        duration = max(0, Double(player.media?.length.intValue ?? 0) / 1000)
        failed = player.state == .error
    }

    func togglePlayback() {
        guard player.media != nil else { return }
        if player.isPlaying { player.pause() } else { start() }
    }

    func seek(_ seconds: Double) {
        guard player.isSeekable, duration > 0, seconds.isFinite else { return }
        let target = min(max(0, seconds), duration)
        let milliseconds = Int32(min(target * 1000, Double(Int32.max)))
        player.time = VLCTime(int: milliseconds)
        position = target
    }

    func changeVolume(_ delta: Double) {
        guard delta.isFinite else { return }
        volume = min(max(volume + delta, 0), 1)
        let audio: VLCAudio? = player.audio
        audio?.volume = Int32((volume * 100).rounded())
    }

    func setRate(_ value: Double) {
        guard [0.75, 1, 1.25, 1.5, 2].contains(value) else { return }
        rate = value
        player.rate = Float(value)
    }

    func toggleFill() {
        fillsScreen.toggle()
        player.videoFitMode = fillsScreen ? .larger : .smaller
    }

    func stop() {
        player.stop()
        player.drawable = nil
        player.media = nil
    }
}

private struct CinemaVLCSurface: UIViewRepresentable {
    let player: VLCMediaPlayer

    func makeUIView(context: Context) -> UIView {
        let surface = UIView()
        surface.backgroundColor = .black
        surface.clipsToBounds = true
        player.drawable = surface
        return surface
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct CinemaCompatibilityPlayer: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @StateObject private var engine = CinemaCompatibilityEngine()
    @State private var controlsVisible = true
    @State private var touchLocked = false
    @State private var subtitleEnabled = true
    @State private var subtitleOffset = 0.0
    @State private var cues: [SubtitleCue] = []
    @State private var restoredPosition = false
    let item: LocalMediaItem
    let onFailure: (CinemaPlaybackFailure, Double) -> Bool
    let onLighterSource: ((Double) -> Void)?
    let onRelay: (Double) -> Void
    @State private var remoteOwner = UUID()
    @State private var lastProgressSave = Date.distantPast
    @State private var reportedFailure = false

    init(item: LocalMediaItem, onFailure: @escaping (CinemaPlaybackFailure, Double) -> Bool,
         onLighterSource: ((Double) -> Void)?, onRelay: @escaping (Double) -> Void) {
        self.item = item
        self.onFailure = onFailure
        self.onLighterSource = onLighterSource
        self.onRelay = onRelay
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()
            CinemaVLCSurface(player: engine.player)
                .onTapGesture { if !touchLocked { controlsVisible.toggle() } }
                .onAppear {
                    if engine.load(item.url, headers: item.requestHeaders, lowBandwidth: item.lowBandwidth == true) {
                        engine.start()
                    }
                }

            VStack(spacing: 14) {
                if controlsVisible && !touchLocked {
                    HStack(spacing: 12) {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.backward")
                                .font(.headline)
                                .padding(10)
                                .background(Circle().fill(Color.black.opacity(0.65)))
                        }
                        Text(item.displayTitle).font(.headline).lineLimit(1)
                        if item.sourceReference?.live == true {
                            Text("LIVE")
                                .font(.caption2.weight(.black))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.red))
                        }
                        Spacer()
                        Button { engine.toggleFill() } label: {
                            Image(systemName: engine.fillsScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                .padding(10)
                                .background(Circle().fill(Color.black.opacity(0.65)))
                        }
                        Button { subtitleEnabled.toggle() } label: {
                            Image(systemName: subtitleEnabled ? "captions.bubble.fill" : "captions.bubble")
                                .padding(10)
                                .background(Circle().fill(Color.black.opacity(0.65)))
                        }
                        Button {
                            touchLocked = true
                            sync()
                        } label: {
                            Image(systemName: "lock.fill")
                                .padding(10)
                                .background(Circle().fill(Color.black.opacity(0.65)))
                        }
                    }
                } else if touchLocked {
                    HStack {
                        Spacer()
                        Button {
                            touchLocked = false
                            sync()
                        } label: {
                            Label(env.translated("فك القفل", "Unlock"), systemImage: "lock.open.fill")
                                .font(.footnote.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Color.black.opacity(0.68)))
                        }
                    }
                }
                if subtitleEnabled, let cue = SRTSubtitleParser.cue(in: cues, at: engine.position, offset: subtitleOffset) {
                    Spacer()
                    Text(cue.text)
                        .font(.title2.weight(.semibold))
                        .padding(10)
                        .background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 8))
                } else {
                    Spacer()
                }
                if controlsVisible && !touchLocked {
                    VStack(spacing: 10) {
                        if engine.duration > 0 {
                            HStack(spacing: 10) {
                                Text(formatTime(engine.position)).font(.caption.monospacedDigit())
                                Slider(
                                    value: Binding(
                                        get: { min(max(0, engine.position), engine.duration) },
                                        set: { engine.seek($0) }
                                    ),
                                    in: 0...max(1, engine.duration)
                                )
                                .tint(env.palette.accent)
                                Text(formatTime(engine.duration)).font(.caption.monospacedDigit())
                            }
                        }
                        HStack(spacing: 28) {
                            Button { engine.seek(engine.position - 10) } label: { Image(systemName: "gobackward.10") }
                                .disabled(engine.duration <= 0)
                            Button { engine.togglePlayback() } label: { Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill") }
                            Button { engine.seek(engine.position + 10) } label: { Image(systemName: "goforward.10") }
                                .disabled(engine.duration <= 0)
                        }
                        .font(.title2)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 16))
                }
                if engine.failed {
                    VStack(spacing: 8) {
                        Text(env.translated("مشغّل التوافق ما قدر يفتح المصدر.", "The compatibility engine could not open this source."))
                        HStack(spacing: 10) {
                            if let onLighterSource {
                                Button(env.translated("كمّل بمصدر أخف", "Try lighter source")) { onLighterSource(engine.position) }
                                    .buttonStyle(.borderedProminent)
                            }
                            Button(env.translated("تشغيل عبر رابط وسيط", "Play via relay URL")) { onRelay(engine.position) }
                                .buttonStyle(.bordered)
                        }
                    }
                    .padding(10)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(22)
            .foregroundStyle(.white)
            UltraDimOverlay(dimLevel: env.dimLevel)
        }
        .task {
            env.setCinemaRemote(owner: remoteOwner) { command in handle(command) }
            while !Task.isCancelled {
                engine.refresh()
                if engine.failed && !reportedFailure {
                    reportedFailure = true
                    if onFailure(.unknown, engine.position) { return }
                }
                if item.sourceReference != nil && Date().timeIntervalSince(lastProgressSave) >= 15 {
                    lastProgressSave = Date()
                    saveProgress()
                }
                if !restoredPosition && engine.player.isSeekable && engine.duration > 0 {
                    restoredPosition = true
                    if item.resumePositionSeconds > 0 { engine.seek(item.resumePositionSeconds) }
                }
                sync()
                do { try await Task.sleep(for: .milliseconds(500)) } catch { break }
            }
        }
        .task(id: item.id) {
            var candidates: [URL] = []
            if let explicit = item.remoteSubtitleURL {
                candidates.append(explicit)
            }
            if let loaded = await AddonAPI.loadFirstWorkingSubtitle(from: candidates) {
                guard !Task.isCancelled else { return }
                cues = loaded.cues
                return
            }
            if let local = item.subtitleURL, let data = try? Data(contentsOf: local) {
                let parsed = SRTSubtitleParser.parse(data: data)
                if !parsed.isEmpty {
                    cues = parsed
                    return
                }
            }
            guard let ref = item.sourceReference, !ref.live else { return }
            let autoSubs = await AddonAPI.fetchArabicSubtitles(from: env.cinemaAddons.addons, type: ref.type, id: ref.videoID)
            let fallbackURLs = autoSubs.compactMap(\.playbackURL).filter { !candidates.contains($0) }
            if let loaded = await AddonAPI.loadFirstWorkingSubtitle(from: fallbackURLs) {
                guard !Task.isCancelled else { return }
                cues = loaded.cues
                subtitleEnabled = true
            }
        }
        .onDisappear {
            saveProgress()
            engine.stop()
            env.clearCinemaRemote(owner: remoteOwner)
        }
    }

    private func saveProgress() {
        if let source = item.sourceReference {
            if engine.position >= 5 {
                env.cinemaWatch.saveProgress(source, seconds: engine.position, duration: engine.duration)
            }
        } else {
            env.library.saveResumePosition(for: item.filename, seconds: engine.position)
        }
    }

    private func handle(_ command: CinemaRemoteCommand) {
        switch command.kind {
        case .playPause: engine.togglePlayback()
        case .seekDelta: engine.seek(engine.position + (command.numericValue ?? 0))
        case .seekAbsolute: if let value = command.numericValue { engine.seek(value) }
        case .volumeDelta: if let value = command.numericValue { engine.changeVolume(value) }
        case .toggleVideoFill: engine.toggleFill()
        case .setVideoRate: if let value = command.numericValue { engine.setRate(value) }
        case .toggleSubtitles: subtitleEnabled.toggle()
        case .subtitleOffsetDelta:
            if let value = command.numericValue, value.isFinite { subtitleOffset += value }
        case .toggleTouchLock: touchLocked.toggle()
        default: break
        }
        engine.refresh()
        sync()
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    private func sync() {
        env.broadcastPlaybackStatus(title: item.displayTitle, subtitle: "ALTIMA Compatibility Player",
                                    isPlaying: engine.isPlaying, currentTime: engine.position,
                                    duration: engine.duration, subtitleEnabled: subtitleEnabled,
                                    subtitleOffset: subtitleOffset, touchLocked: touchLocked,
                                    playerVolume: engine.volume, videoRate: engine.rate,
                                    videoFillsScreen: engine.fillsScreen)
    }
}
#endif
