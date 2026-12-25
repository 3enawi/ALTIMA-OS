import SwiftUI

public struct AppCoordinatorView: View {
    @EnvironmentObject var env: AppEnvironment
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingSplash = true

    public var body: some View {
        let palette = env.palette
        let l10n = env.l10n

        ZStack {
            palette.background.ignoresSafeArea()

            VStack(spacing: 0) {
                TopStatusBarView(env: env, palette: palette, l10n: l10n)

                Group {
                    switch env.activeSection {
                    case .home, .navigation:
                        NavigationDriveView()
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

                PersistentDockView(
                    selectedSection: $env.activeSection,
                    palette: palette,
                    l10n: l10n
                )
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
