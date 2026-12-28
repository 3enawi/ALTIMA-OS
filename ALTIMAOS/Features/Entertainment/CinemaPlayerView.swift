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

    private let onCompatibilityRequested: ((Double) -> Void)?
    private let onFailure: ((CinemaPlaybackFailure, Double) -> Bool)?
    private let onLighterSource: ((Double) -> Void)?
    private let onRelay: ((Double) -> Void)?
    @State private var failureReason: CinemaPlaybackFailure = .unknown
    @State private var lastProgressSave = Date.distantPast
    @State private var remoteOwner = UUID()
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
    @State private var subtitleEnabled: Bool
    @State private var useEmbeddedSubtitles = false
    @State private var availableSubtitles: [CinemaSubtitleOption]
    @State private var activeSubtitleID: String?
    @State private var subtitleOffset: Double = 0
    @State private var subtitleFontSize: CGFloat = 24
    @State private var showingSubPicker = false
    @State private var remoteSubtitleFailed = false
    @State private var subtitleSwitchTask: Task<Void, Never>?

    // Parking Break Timer
    @State private var sleepMinutesRemaining: Int = 0
    @State private var autoNextCountdown: Int?

    init(item: LocalMediaItem, onCompatibilityRequested: ((Double) -> Void)? = nil,
         onFailure: ((CinemaPlaybackFailure, Double) -> Bool)? = nil,
         onLighterSource: ((Double) -> Void)? = nil, onRelay: ((Double) -> Void)? = nil) {
        self.onCompatibilityRequested = onCompatibilityRequested
        self.onFailure = onFailure
        self.onLighterSource = onLighterSource
        self.onRelay = onRelay
        _currentItem = State(initialValue: item)
        _subtitleEnabled = State(initialValue: !(item.autoSubtitlesDisabled == true && item.remoteSubtitleURL == nil))
        _availableSubtitles = State(initialValue: item.availableSubtitles ?? [])
        _activeSubtitleID = State(initialValue: item.remoteSubtitleURL?.absoluteString)
        let asset: AVURLAsset
        if let headers = item.requestHeaders, !headers.isEmpty {
            asset = AVURLAsset(url: item.url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        } else {
            asset = AVURLAsset(url: item.url)
        }
        let playback = AVPlayerItem(asset: asset)
        let qualityMode = CinemaQualityMode(rawValue: item.qualityMode ?? "")
            ?? (item.lowBandwidth == true ? .saver : .balanced)
        if qualityMode.avPeakBitRate > 0 {
            playback.preferredPeakBitRate = qualityMode.avPeakBitRate
        }
        if qualityMode.avMaxResolution != .zero {
            playback.preferredMaximumResolution = qualityMode.avMaxResolution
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
                if subtitleEnabled && !useEmbeddedSubtitles,
                   let activeCue = SRTSubtitleParser.cue(in: cues, at: currentTime, offset: subtitleOffset) {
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
                if status == .readyToPlay {
                    syncEmbeddedLegibleTrack()
                } else if status == .failed {
                    handleFailure(CinemaPlaybackFailure(error: item.error, status: item.errorLog()?.events.last?.errorStatusCode))
                    return
                }
            }
        }
        .task(id: currentItem.id) {
            guard currentItem.sourceReference?.live == true else { return }
            var waitingSince: Date?
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { break }
                if isPlaying && player.timeControlStatus == .waitingToPlayAtSpecifiedRate {
                    if waitingSince == nil { waitingSince = Date() }
                    if let waitingSince, Date().timeIntervalSince(waitingSince) >= 12 {
                        handleFailure(.network)
                        return
                    }
                } else {
                    waitingSince = nil
                }
            }
        }
        .task(id: currentItem.id) {
            remoteSubtitleFailed = false
            let explicitURL = currentItem.remoteSubtitleURL
            let autoDisabled = currentItem.autoSubtitlesDisabled == true

            // Keep available subtitle tracks populated for the live in-player CC menu
            if availableSubtitles.isEmpty, let ref = currentItem.sourceReference, !ref.live {
                let fetched = await AddonAPI.fetchSubtitleOptions(from: env.cinemaAddons.addons, type: ref.type, id: ref.videoID)
                if !Task.isCancelled && !fetched.isEmpty {
                    availableSubtitles = fetched
                }
            }

            if autoDisabled && explicitURL == nil {
                subtitleEnabled = false
                useEmbeddedSubtitles = false
                syncEmbeddedLegibleTrack()
                return
            }

            if let explicitURL {
                if let loaded = await AddonAPI.loadFirstWorkingSubtitle(from: [explicitURL]) {
                    guard !Task.isCancelled else { return }
                    cues = loaded.cues
                    activeSubtitleID = loaded.url.absoluteString
                    useEmbeddedSubtitles = false
                    subtitleEnabled = true
                    syncEmbeddedLegibleTrack()
                    return
                }
                if autoDisabled {
                    if !Task.isCancelled { remoteSubtitleFailed = true }
                    syncEmbeddedLegibleTrack()
                    return
                }
            }

            guard let ref = currentItem.sourceReference, !ref.live else {
                if !Task.isCancelled, explicitURL != nil {
                    remoteSubtitleFailed = true
                }
                syncEmbeddedLegibleTrack()
                return
            }

            let arabicCandidates = availableSubtitles.filter(\.isArabic).map(\.url).filter { $0 != explicitURL }
            let fallbackURLs: [URL]
            if !arabicCandidates.isEmpty {
                fallbackURLs = arabicCandidates
            } else {
                let autoSubs = await AddonAPI.fetchArabicSubtitles(from: env.cinemaAddons.addons, type: ref.type, id: ref.videoID)
                fallbackURLs = autoSubs.compactMap(\.playbackURL).filter { $0 != explicitURL }
            }
            if let loaded = await AddonAPI.loadFirstWorkingSubtitle(from: fallbackURLs) {
                guard !Task.isCancelled else { return }
                cues = loaded.cues
                activeSubtitleID = loaded.url.absoluteString
                useEmbeddedSubtitles = false
                subtitleEnabled = true
                remoteSubtitleFailed = false
                syncEmbeddedLegibleTrack()
            } else if !Task.isCancelled, explicitURL != nil {
                remoteSubtitleFailed = true
            }
        }
        .onChange(of: subtitleEnabled) { _, _ in syncEmbeddedLegibleTrack() }
        .onChange(of: useEmbeddedSubtitles) { _, _ in syncEmbeddedLegibleTrack() }
        .overlay(alignment: .top) {
            if remoteSubtitleFailed && showControls {
                Text(env.translated("تعذر تحميل الترجمة أو صيغتها غير مدعومة.", "Could not load this subtitle or its format is unsupported."))
                    .font(.footnote).padding(8).background(.regularMaterial, in: Capsule())
                    .padding(.top, 68)
                    .allowsHitTesting(false)
            }
        }
        .alert(env.translated("تعذّر تشغيل الفيديو", "Video could not play"), isPresented: $playbackFailed) {
            if let onCompatibilityRequested {
                Button(env.translated("جرّب مشغّل التوافق الداخلي", "Try compatibility engine")) { onCompatibilityRequested(currentTime) }
            }
            if let onLighterSource {
                Button(env.translated("كمّل بمصدر أخف", "Try lighter source")) { onLighterSource(currentTime) }
            }
            if let onRelay {
                Button(env.translated("تشغيل عبر رابط وسيط", "Play via relay URL")) { onRelay(currentTime) }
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
            Text(failureReason.message(env))
        }
        .onDisappear {
            saveProgress()
            detachPlayer()
            env.clearCinemaRemote(owner: remoteOwner)
        }
    }

    private func handleFailure(_ failure: CinemaPlaybackFailure) {
        guard !playbackFailed else { return }
        isPlaying = false
        player.pause()
        failureReason = failure
        if onFailure?(failure, currentTime) != true {
            playbackFailed = true
            syncStatusToPhone()
        }
    }

    private func saveProgress() {
        if let reference = currentItem.sourceReference {
            if currentTime >= 5 { env.cinemaWatch.saveProgress(reference, seconds: currentTime, duration: duration) }
        } else {
            env.library.saveResumePosition(for: currentItem.filename, seconds: currentTime)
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

                    // Subtitle track switcher menu (prevents double subtitles!)
                    Menu {
                        Button {
                            subtitleSwitchTask?.cancel()
                            subtitleEnabled = false
                            useEmbeddedSubtitles = false
                            activeSubtitleID = nil
                            syncEmbeddedLegibleTrack()
                            syncStatusToPhone()
                        } label: {
                            HStack {
                                Text(env.translated("إيقاف الترجمة", "Subtitles Off"))
                                if !subtitleEnabled { Image(systemName: "checkmark") }
                            }
                        }
                        Button {
                            subtitleSwitchTask?.cancel()
                            useEmbeddedSubtitles = true
                            subtitleEnabled = true
                            activeSubtitleID = nil
                            syncEmbeddedLegibleTrack()
                            syncStatusToPhone()
                        } label: {
                            HStack {
                                Text(env.translated("ترجمة الفيديو المدمجة", "Embedded Video Track"))
                                if subtitleEnabled && useEmbeddedSubtitles { Image(systemName: "checkmark") }
                            }
                        }
                        if !availableSubtitles.isEmpty {
                            Divider()
                            ForEach(availableSubtitles) { option in
                                Button {
                                    switchRemoteSubtitle(to: option)
                                } label: {
                                    HStack {
                                        Text(option.label)
                                        if subtitleEnabled && !useEmbeddedSubtitles && activeSubtitleID == option.id {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                        Divider()
                        Button {
                            showingSubPicker = true
                        } label: {
                            Label(env.translated("تحميل ملف SRT من الجهاز", "Load SRT from Files"), systemImage: "folder")
                        }
                    } label: {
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
                if currentItem.sourceReference != nil && Date().timeIntervalSince(lastProgressSave) >= 15 {
                    lastProgressSave = Date()
                    saveProgress()
                }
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
        subtitleSwitchTask?.cancel()
        if let obs = timeObserver {
            player.removeTimeObserver(obs)
            timeObserver = nil
        }
        player.pause()
    }

    @MainActor
    private func syncEmbeddedLegibleTrack() {
        guard let avItem = player.currentItem else { return }
        let wantsEmbedded = subtitleEnabled && useEmbeddedSubtitles
        Task {
            guard let group = try? await avItem.asset.loadMediaSelectionGroup(for: .legible) else { return }
            await MainActor.run {
                if wantsEmbedded {
                    let preferred = group.options.first { ($0.locale?.language.languageCode?.identifier ?? "").hasPrefix("ar") }
                        ?? group.defaultOption
                        ?? group.options.first
                    avItem.select(preferred, in: group)
                } else {
                    avItem.select(nil, in: group)
                }
            }
        }
    }

    private func switchRemoteSubtitle(to option: CinemaSubtitleOption) {
        subtitleSwitchTask?.cancel()
        remoteSubtitleFailed = false
        subtitleSwitchTask = Task {
            guard let loaded = await AddonAPI.loadFirstWorkingSubtitle(from: [option.url]) else {
                if !Task.isCancelled {
                    await MainActor.run { remoteSubtitleFailed = true }
                }
                return
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                cues = loaded.cues
                activeSubtitleID = option.id
                useEmbeddedSubtitles = false
                subtitleEnabled = true
                remoteSubtitleFailed = false
                syncEmbeddedLegibleTrack()
                syncStatusToPhone()
            }
        }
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
        activeSubtitleID = nil
        useEmbeddedSubtitles = false
        subtitleEnabled = !cues.isEmpty
        syncEmbeddedLegibleTrack()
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
        env.setCinemaRemote(owner: remoteOwner) { cmd in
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
