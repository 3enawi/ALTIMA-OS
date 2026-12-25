import SwiftUI

@main
struct AltimaOSApp: App {
    @StateObject private var env = AppEnvironment()

    var body: some Scene {
        WindowGroup {
            AppCoordinatorView()
                .environmentObject(env)
                .onOpenURL { url in
                    env.logger.info("URL", "Opened URL: \(url.absoluteString)")
                }
        }
        .commands {
            CommandMenu("ALTIMA OS") {
                Button("Home") { env.activeSection = .home }
                    .keyboardShortcut("1", modifiers: .command)
                Button("Navigation") { env.activeSection = .navigation }
                    .keyboardShortcut("2", modifiers: .command)
                Button("Performance & HUD") { env.activeSection = .performance }
                    .keyboardShortcut("3", modifiers: .command)
                Button("Parked Cinema") { env.activeSection = .cinema }
                    .keyboardShortcut("4", modifiers: .command)
                Button("Music") { env.activeSection = .music }
                    .keyboardShortcut("5", modifiers: .command)
                Divider()
                Button("Play / Pause") {
                    env.handleRemoteCommand(CinemaRemoteCommand(kind: .playPause))
                }
                .keyboardShortcut(.space, modifiers: [])
                Button("Toggle HUD") {
                    env.showFullScreenHUD.toggle()
                }
                .keyboardShortcut("h", modifiers: .command)
            }
        }
    }
}
