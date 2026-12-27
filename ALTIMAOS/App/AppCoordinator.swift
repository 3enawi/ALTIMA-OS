import SwiftUI

public struct AppCoordinatorView: View {
    @EnvironmentObject var env: AppEnvironment
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingSplash = true
    @AppStorage("cockpit.showAudio") private var showAudio = true

    private var driveAudioPanel: some View {
        let arabic = env.language == .arabic
        return VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "waveform")
                .font(.system(size: 27, weight: .medium))
                .foregroundStyle(env.palette.accent)
            Text(arabic ? "الصوت" : "Audio")
                .font(.title2.weight(.semibold))
            Text(env.audio.currentAudioDuration > 0 ? env.audio.currentAudioTitle : (arabic ? "اختر مقطعاً من المكتبة" : "Choose a track from your library"))
                .font(.body)
                .foregroundStyle(env.palette.secondaryText)
                .lineLimit(2)
            if env.audio.currentAudioDuration > 0 {
                ProgressView(value: min(env.audio.currentAudioTime, env.audio.currentAudioDuration), total: env.audio.currentAudioDuration)
                Button {
                    env.audio.togglePlayPause()
                } label: {
                    Image(systemName: env.audio.isPlayingLocalAudio ? "pause.fill" : "play.fill")
                        .font(.title2)
                        .frame(width: 60, height: 56)
                }
                .accessibilityLabel(env.audio.isPlayingLocalAudio ? (arabic ? "إيقاف مؤقت" : "Pause") : (arabic ? "تشغيل" : "Play"))
            }
            Button(arabic ? "مكتبة الصوت" : "Audio library") { env.activeSection = .music }
                .frame(minHeight: 48)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(env.palette.surface)
    }

    private var theaterFullScreen: Bool {
        env.parkedConfirmed && env.activeSection == .cinema &&
            env.preferredCinemaTab == 0 && env.inAppBrowser.isExpandedFullScreen
    }

    public var body: some View {
        let palette = env.palette
        let l10n = env.l10n

        ZStack {
            palette.background.ignoresSafeArea()

            VStack(spacing: 0) {
                if !theaterFullScreen {
                    TopStatusBarView(env: env, palette: palette, l10n: l10n)
                }

                Group {
                    switch env.activeSection {
                    case .home, .navigation:
                        GeometryReader { geometry in
                            HStack(spacing: 0) {
                                NavigationDriveView()
                                if showAudio && geometry.size.width >= 850 {
                                    driveAudioPanel.frame(width: 248)
                                }
                            }
                        }
                    case .performance:
                        PerformanceHUDView()
                    case .cinema:
                        ParkedCinemaView()
                    case .music:
                        MusicAndAudioView()
                    case .connections:
                        ConnectionsView()
                    case .remote:
                        RemoteControlView()
                    case .diagnostics:
                        DiagnosticsCenterView()
                    case .settings:
                        SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if !theaterFullScreen {
                    PersistentDockView(
                        selectedSection: $env.activeSection,
                        showAudio: $showAudio,
                        palette: palette,
                        l10n: l10n
                    )
                }
            }
            .environment(\.layoutDirection, env.language.isRTL ? .rightToLeft : .leftToRight)

            UltraDimOverlay(dimLevel: env.dimLevel)

            if showingSplash {
                BootSplashView(accent: palette.accent)
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(palette.isDark ? .dark : .light)
        .fullScreenCover(item: $env.activeVideoItem) { item in
            CinemaPlayerView(item: item)
                .environmentObject(env)
        }
        .fullScreenCover(isPresented: $env.showFullScreenHUD) {
            WindshieldHUDView()
                .environmentObject(env)
        }
        .task {
            let args = ProcessInfo.processInfo.arguments
            if let sectionArg = args.first(where: { $0.hasPrefix("--ci-section=") }) {
                let raw = String(sectionArg.dropFirst("--ci-section=".count))
                if let matched = AppSection.allCases.first(where: { $0.rawValue.lowercased() == raw.lowercased() }) {
                    env.activeSection = matched
                }
            }
            env.bootServices()
            if args.contains("--ci-fast-boot") {
                showingSplash = false
            } else {
                try? await Task.sleep(nanoseconds: 750_000_000)
                withAnimation(.easeOut(duration: 0.3)) {
                    showingSplash = false
                }
            }
        }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { break }
                env.location.expireStalePhoneFix()
            }
        }
        .onChange(of: env.cinemaMotionDetected) { _, moving in
            if moving {
                env.parkedConfirmed = false
                env.activeVideoItem = nil
                env.inAppBrowser.webView.stopLoading()
                env.inAppBrowser.webView.pauseAllMediaPlayback(completionHandler: nil)
                if env.activeSection == .cinema { env.activeSection = .navigation }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                env.handleAppBecameActive()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            env.logger.warn("Memory", "Received system memory warning — pausing G-Force & trimming state.")
            env.location.stopMotionUpdates()
        }
    }
}
