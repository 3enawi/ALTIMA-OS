import Combine
import AVFoundation
import AVKit
import SwiftUI
import UniformTypeIdentifiers

private struct RawPlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    let videoGravity: AVLayerVideoGravity

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = videoGravity
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        uiView.playerLayer.player = player
        uiView.playerLayer.videoGravity = videoGravity
    }

    final class PlayerContainerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

public struct CinemaPlayerView: View {
    @EnvironmentObject var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private let onCompatibilityRequested: (() -> Void)?
    @State private var currentItem: LocalMediaItem
    @State private var player: AVPlayer
    @State private var timeObserver: Any?
    @State private var playbackFailed = false
    @State private var isPlaying = true
    @State private var currentTime: Double = 0
    @State private var duration: Double = 0
    @State private var showControls = true
    @State private var touchLocked = false
    @State private var smartFill = false
    @State private var playbackRate: Float = 1.0

    // Subtitles (Arabic SRT / VTT placed cleanly in bottom black bar for 4:3!)
    @State private var cues: [SubtitleCue] = []
    @State private var subtitleEnabled = true
    @State private var subtitleOffset: Double = 0
    @State private var subtitleFontSize: CGFloat = 24
    @State private var showingSubPicker = false
    @State private var remoteSubtitleFailed = false

    // Parking Break Timer
    @State private var sleepMinutesRemaining: Int = 0
    @State private var autoNextCountdown: Int?

    public init(item: LocalMediaItem, onCompatibilityRequested: (() -> Void)? = nil) {
        self.onCompatibilityRequested = onCompatibilityRequested
        _currentItem = State(initialValue: item)
        let playback = AVPlayerItem(url: item.url)
        if item.lowBandwidth == true {
            playback.preferredPeakBitRate = 1_500_000
            playback.preferredMaximumResolution = CGSize(width: 854, height: 480)
        }
        let p = AVPlayer(playerItem: playback)
        _player = State(initialValue: p)
    }

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                RawPlayerLayerView(
                    player: player,
                    videoGravity: smartFill ? .resizeAspectFill : .resizeAspect
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    if !touchLocked { seek(by: 10) }
                }
                .onTapGesture(count: 1) {
                    if !touchLocked {
                        withAnimation(.easeInOut(duration: 0.2)) { showControls.toggle() }
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 35)
                        .onEnded { value in
                            guard !touchLocked else { return }
                            let dx = value.translation.width
                            let dy = value.translation.height
                            if abs(dx) > abs(dy) {
                                seek(by: dx > 0 ? 15 : -15)
                            } else if value.startLocation.x < 180 {
                                env.dimLevel = min(max(env.dimLevel + (dy > 0 ? 0.12 : -0.12), 0), 0.72)
                            }
                        }
                )

                // Dedicated 4:3 bottom black-bar subtitle lane (never covers faces!)
                if subtitleEnabled, let activeCue = SRTSubtitleParser.cue(in: cues, at: currentTime, offset: subtitleOffset) {
                    Text(activeCue.text)
                        .font(.system(size: subtitleFontSize, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: 70)
                        .background(Color.black.opacity(0.92))
                }
            }

            if showControls && !touchLocked {
                controlsOverlay
            }

            if touchLocked {
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            touchLocked = false
                            syncStatusToPhone()
                        } label: {
                            Label("Unlock", systemImage: "lock.open.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(12)
                                .background(Capsule().fill(Color.black.opacity(0.65)))
                        }
                    }
                    .padding(20)
                    Spacer()
                }
            }

            if let countdown = autoNextCountdown, let next = env.library.nextEpisode(after: currentItem) {
                VStack {
                    Spacer()
                    HStack(spacing: 16) {
                        Text("Next: \(next.displayTitle) in \(countdown)s")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                        Button("Play Now") { loadEpisode(next) }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(env.palette.accent))
                            .foregroundStyle(.white)
                        Button("Cancel") { autoNextCountdown = nil }
                            .foregroundStyle(.gray)
                    }
                    .padding(18)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.12)))
                    .padding(.bottom, 96)
                }
            }

            UltraDimOverlay(dimLevel: env.dimLevel)
        }
        .statusBarHidden(true)
        .fileImporter(isPresented: $showingSubPicker, allowedContentTypes: [.plainText, .data]) { result in
            if case let .success(url) = result {
                loadSubtitles(from: url)
            }
        }
        .onAppear {
            attachPlayer()
            wireRemoteCommands()
        }
        .task(id: currentItem.id) {
            playbackFailed = false
            guard let item = player.currentItem else { return }
            for await status in item.publisher(for: \.status).values {
                if status == .failed {
                    isPlaying = false
                    playbackFailed = true
                    syncStatusToPhone()
                    return
                }
            }
        }
        .task(id: currentItem.id) {
            guard let url = currentItem.remoteSubtitleURL else { return }
            do {
                let data = try await AddonAPI.subtitleData(url)
                guard !Task.isCancelled else { return }
                let loaded = SRTSubtitleParser.parse(data: data)
                cues = loaded
                remoteSubtitleFailed = loaded.isEmpty
            } catch {
                if !Task.isCancelled { remoteSubtitleFailed = true }
            }
        }
        .overlay(alignment: .top) {
            if remoteSubtitleFailed && showControls {
                Text(env.translated("تعذر تحميل الترجمة أو صيغتها غير مدعومة.", "Could not load this subtitle or its format is unsupported."))
                    .font(.footnote).padding(8).background(.regularMaterial, in: Capsule())
                    .padding(.top, 68)
                    .allowsHitTesting(false)
            }
        }
        .alert(env.translated("تعذّر تشغيل الفيديو", "Video could not play"), isPresented: $playbackFailed) {
            if let onCompatibilityRequested, currentItem.streamURL == nil || currentItem.streamURL?.scheme?.lowercased() == "https" {
                Button(env.translated("جرّب مشغّل التوافق الداخلي", "Try compatibility engine")) { onCompatibilityRequested() }
            }
            if let original = currentItem.streamURL, let vlc = AddonAPI.vlcURL(for: original) {
                Button(env.translated("افتح نفس الرابط في VLC", "Open original URL in VLC")) {
                    guard env.parkedConfirmed, !env.cinemaMotionDetected else { return }
                    openURL(vlc) { accepted in
                        if accepted { dismiss() }
                    }
                }
            }
            Button(env.translated("إغلاق", "Close")) { dismiss() }
        } message: {
            Text(currentItem.streamURL == nil
                 ? env.translated("تحقق من الملف.", "Check the file.")
                 : env.translated("قد يرفض iPadOS اتصال HTTP أو تكون صيغة البث غير مدعومة. جرّب مصدراً آخر.",
                                  "iPadOS may block HTTP, or the video format may be unsupported. Try another source."))
        }
        .onDisappear {
            env.library.saveResumePosition(for: currentItem.filename, seconds: currentTime)
            detachPlayer()
            env.onCinemaRemoteCommand = nil
        }
    }

    private var controlsOverlay: some View {
        VStack {
            // Top Bar
            HStack(spacing: 14) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.down.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.white)
                }
                Text(currentItem.displayTitle)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer()
                Button { smartFill.toggle() } label: {
                    Text(smartFill ? "4:3 Fill" : "Original")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Color.white.opacity(0.18)))
                }
                Button { showingSubPicker = true } label: {
                    Text("Load SRT")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Color.white.opacity(0.18)))
                }
                Button {
                    touchLocked = true
                    syncStatusToPhone()
                } label: {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.18)))
                }
            }
            .padding(20)
            .background(LinearGradient(colors: [Color.black.opacity(0.78), .clear], startPoint: .top, endPoint: .bottom))

            Spacer()

            // Bottom Control Deck
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Text(formatTime(currentTime)).font(.system(size: 12, design: .monospaced)).foregroundStyle(.white)
                    Slider(value: $currentTime, in: 0...max(1, duration)) { editing in
                        if !editing {
                            player.seek(to: CMTime(seconds: currentTime, preferredTimescale: 600))
                        }
                    }
                    .tint(env.palette.accent)
                    Text(formatTime(duration)).font(.system(size: 12, design: .monospaced)).foregroundStyle(.white)
                }

                HStack(spacing: 20) {
                    Button {
                        if let prev = env.library.previousEpisode(before: currentItem) { loadEpisode(prev) }
                    } label: { Image(systemName: "backward.end.fill").font(.system(size: 20)).foregroundStyle(.white) }

                    Button { seek(by: -10) } label: { Image(systemName: "gobackward.10").font(.system(size: 24)).foregroundStyle(.white) }

                    Button { togglePlayPause() } label: {
                        Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 52))
                            .foregroundStyle(.white)
                    }

                    Button { seek(by: 10) } label: { Image(systemName: "goforward.10").font(.system(size: 24)).foregroundStyle(.white) }

                    Button {
                        if let next = env.library.nextEpisode(after: currentItem) { loadEpisode(next) }
                    } label: { Image(systemName: "forward.end.fill").font(.system(size: 20)).foregroundStyle(.white) }

                    Spacer()

                    // Subtitle sync controls
                    Button { subtitleEnabled.toggle(); syncStatusToPhone() } label: {
                        Image(systemName: subtitleEnabled ? "captions.bubble.fill" : "captions.bubble")
                            .font(.system(size: 20))
                            .foregroundStyle(subtitleEnabled ? env.palette.accent : .white)
                    }
                    HStack(spacing: 4) {
                        Button("-0.5s") { subtitleOffset -= 0.5 }.font(.system(size: 11, weight: .bold))
                        Text(String(format: "%+.1fs", subtitleOffset)).font(.system(size: 11, design: .monospaced))
                        Button("+0.5s") { subtitleOffset += 0.5 }.font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(.white)

                    // Speed cycle
                    Button {
                        let rates: [Float] = [1.0, 1.25, 1.5, 2.0, 0.75]
                        let nextIdx = ((rates.firstIndex(of: playbackRate) ?? 0) + 1) % rates.count
                        playbackRate = rates[nextIdx]
                        if isPlaying { player.rate = playbackRate }
                    } label: {
                        Text(String(format: "%.2gx", playbackRate))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.white.opacity(0.18)))
                    }

                    // Sleep timer
                    Button {
                        let options = [0, 15, 30, 60]
                        let nextIdx = ((options.firstIndex(of: sleepMinutesRemaining) ?? 0) + 1) % options.count
                        sleepMinutesRemaining = options[nextIdx]
                    } label: {
                        Text(sleepMinutesRemaining == 0 ? "Timer" : "\(sleepMinutesRemaining)m")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(sleepMinutesRemaining > 0 ? .orange : .white)
                    }
                }
            }
            .padding(20)
            .background(LinearGradient(colors: [.clear, Color.black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
        }
    }

    private func attachPlayer() {
        if let subURL = currentItem.subtitleURL {
            loadSubtitles(from: subURL)
        }
        if currentItem.resumePositionSeconds > 3 {
            player.seek(to: CMTime(seconds: currentItem.resumePositionSeconds, preferredTimescale: 600))
        }
        player.play()
        player.rate = playbackRate
        isPlaying = true

        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            Task { @MainActor in
                guard time.seconds.isFinite else { return }
                currentTime = time.seconds
                if let itemDur = player.currentItem?.duration.seconds, itemDur.isFinite && itemDur > 0 {
                    duration = itemDur
                }
                if duration > 10 && currentTime >= duration - 1.2 && autoNextCountdown == nil {
                    if env.library.nextEpisode(after: currentItem) != nil {
                        autoNextCountdown = 5
                        startAutoNextTimer()
                    }
                }
                syncStatusToPhone()
            }
        }
    }

    private func detachPlayer() {
        if let obs = timeObserver {
            player.removeTimeObserver(obs)
            timeObserver = nil
        }
        player.pause()
    }

    private func togglePlayPause() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            player.rate = playbackRate
            isPlaying = true
        }
        syncStatusToPhone()
    }

    private func seek(by seconds: Double) {
        guard duration > 0 else { return }
        let target = min(max(0, currentTime + seconds), duration)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        currentTime = target
    }

    private func loadSubtitles(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return }
        cues = SRTSubtitleParser.parse(data: data)
        subtitleEnabled = !cues.isEmpty
        env.logger.info("Cinema", "Loaded \(cues.count) subtitle cues from \(url.lastPathComponent)")
    }

    private func loadEpisode(_ next: LocalMediaItem) {
        env.library.saveResumePosition(for: currentItem.filename, seconds: currentTime)
        detachPlayer()
        autoNextCountdown = nil
        currentItem = next
        let previousVolume = player.volume
        player = AVPlayer(url: next.url)
        player.volume = previousVolume
        currentTime = 0
        duration = 0
        cues = []
        attachPlayer()
    }

    private func startAutoNextTimer() {
        Task { @MainActor in
            while let count = autoNextCountdown, count > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if let c = autoNextCountdown { autoNextCountdown = c - 1 }
            }
            if autoNextCountdown == 0, let next = env.library.nextEpisode(after: currentItem) {
                loadEpisode(next)
            }
        }
    }

    private func wireRemoteCommands() {
        env.onCinemaRemoteCommand = { cmd in
            switch cmd.kind {
            case .playPause: togglePlayPause()
            case .seekAbsolute:
                if let time = cmd.numericValue, time.isFinite, duration > 0 {
                    seek(by: min(max(0, time), duration) - currentTime)
                }
            case .seekDelta:
                if let delta = cmd.numericValue, delta.isFinite { seek(by: delta) }
            case .volumeDelta:
                if let delta = cmd.numericValue, delta.isFinite {
                    player.volume = Float(min(max(Double(player.volume) + delta, 0), 1))
                }
            case .nextEpisode:
                if let next = env.library.nextEpisode(after: currentItem) { loadEpisode(next) }
            case .previousEpisode:
                if let prev = env.library.previousEpisode(before: currentItem) { loadEpisode(prev) }
            case .toggleVideoFill:
                smartFill.toggle()
            case .setVideoRate:
                if let rate = cmd.numericValue, [0.75, 1, 1.25, 1.5, 2].contains(rate) {
                    playbackRate = Float(rate)
                    if isPlaying { player.rate = playbackRate }
                }
            case .toggleSubtitles: subtitleEnabled.toggle()
            case .subtitleOffsetDelta: subtitleOffset += (cmd.numericValue ?? 0.5)
            case .toggleTouchLock: touchLocked.toggle()
            default: break
            }
            syncStatusToPhone()
        }
    }

    private func syncStatusToPhone() {
        env.broadcastPlaybackStatus(
            title: currentItem.displayTitle,
            subtitle: currentItem.subtitleFilename ?? "Local Video",
            isPlaying: isPlaying,
            currentTime: currentTime,
            duration: duration,
            subtitleEnabled: subtitleEnabled,
            subtitleOffset: subtitleOffset,
            touchLocked: touchLocked,
            playerVolume: Double(player.volume),
            videoRate: Double(playbackRate),
            videoFillsScreen: smartFill
        )
    }

    private func formatTime(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        let h = s / 3600
        let m = (s % 3600) / 60
        let sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
}
