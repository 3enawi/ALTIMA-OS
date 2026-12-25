import SwiftUI

public struct RemoteControlView: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var lastKeyEvent: String = "Press any Bluetooth remote or keyboard key..."
    @FocusState private var captureFocused: Bool
    @State private var scratchInput: String = ""

    public var body: some View {
        let palette = env.palette

        HStack(spacing: 16) {
            OEMCard(palette: palette) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Bluetooth Remote & Keyboard Tester")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                    Text("Pair any standard Bluetooth media remote or keyboard in iPadOS Settings. ALTIMA OS responds to in-app shortcuts and Spacebar play/pause.")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.secondaryText)

                    TextField("Tap here to test remote key events", text: $scratchInput)
                        .focused($captureFocused)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                        .foregroundStyle(palette.primaryText)
                        .onChange(of: scratchInput) { _, newValue in
                            if let last = newValue.last {
                                lastKeyEvent = "Received key: '\(last)'"
                                scratchInput = ""
                            }
                        }

                    Text(lastKeyEvent)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.accent)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceElevated))

                    Text("Note: Global remapping of unrelated iPadOS apps or factory Nissan steering-wheel buttons requires external hardware integration.")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondaryText)
                }
            }

            OEMCard(palette: palette) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("In-App Shortcuts")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                    shortcutRow("Space", "Play / Pause", palette: palette)
                    shortcutRow("⌘ + 1", "Home Dashboard", palette: palette)
                    shortcutRow("⌘ + 2", "Navigation", palette: palette)
                    shortcutRow("⌘ + 3", "Performance & HUD", palette: palette)
                    shortcutRow("⌘ + 4", "Parked Cinema", palette: palette)
                    shortcutRow("⌘ + 5", "Music & AUX EQ", palette: palette)
                    shortcutRow("⌘ + H", "Toggle Windshield HUD", palette: palette)
                    Divider().overlay(palette.border)
                    Text("For full reclined Cinema Remote control, open ALTIMA Link on your iPhone!")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accent)
                }
            }
            .frame(width: 340)
        }
        .padding(18)
        .onAppear { captureFocused = true }
    }

    private func shortcutRow(_ key: String, _ desc: String, palette: AltimaPalette) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(palette.primaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8).fill(palette.surfaceElevated))
            Text(desc)
                .font(.system(size: 13))
                .foregroundStyle(palette.secondaryText)
            Spacer()
        }
    }
}
