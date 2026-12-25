import SwiftUI

public struct SettingsView: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var zyrynCustomScheme: String = "zyryn://"
    @State private var showResetConfirm = false

    public var body: some View {
        let palette = env.palette

        ScrollView {
            VStack(spacing: 16) {
                // General & Appearance
                OEMCard(palette: palette) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("General & Display").font(.system(size: 17, weight: .bold)).foregroundStyle(palette.primaryText)

                        Picker("Language", selection: $env.language) {
                            ForEach(AppLanguage.allCases) { lang in
                                Text(lang.displayName).tag(lang)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker("Appearance", selection: $env.appearanceMode) {
                            ForEach(AltimaAppearanceMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker("Accent Theme", selection: $env.accentPreset) {
                            ForEach(AltimaAccentPreset.allCases) { preset in
                                Text(preset.rawValue).tag(preset)
                            }
                        }
                        .pickerStyle(.segmented)

                        HStack {
                            Text("Ultra-Dim Overlay")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.primaryText)
                            Slider(value: $env.dimLevel, in: 0...0.72).tint(palette.accent)
                            Text("\(Int(env.dimLevel * 100))%")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(palette.secondaryText)
                        }
                    }
                }

                // Entertainment / Zyryn Launch Mode Presets
                OEMCard(palette: palette) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Zyryn Pinned App Launch Mode").font(.system(size: 16, weight: .bold)).foregroundStyle(palette.primaryText)
                        Text("Zyryn is permanently pinned #1 in Parked Cinema and Home. Choose a direct launch preset or customize:")
                            .font(.system(size: 12)).foregroundStyle(palette.secondaryText)
                        HStack(spacing: 8) {
                            zyrynPresetButton("Direct (zyryn://)", url: "zyryn://", palette: palette)
                            zyrynPresetButton("Apple Shortcuts", url: "shortcuts://run-shortcut?name=Open%20Zyryn", palette: palette)
                            zyrynPresetButton("App Store Link", url: "https://apps.apple.com/app/id6789322932", palette: palette)
                        }
                        HStack {
                            TextField("zyryn://", text: $zyrynCustomScheme)
                                .textFieldStyle(.plain)
                                .foregroundStyle(palette.primaryText)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                                .textInputAutocapitalization(.never)
                            Button("Save") {
                                if let idx = env.library.shortcuts.firstIndex(where: { $0.name.lowercased() == "zyryn" }) {
                                    env.library.shortcuts[idx].primaryURL = zyrynCustomScheme.trimmingCharacters(in: .whitespaces)
                                }
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(palette.accent))
                        }
                        Text("Shortcuts tip: Create a shortcut named \"Open Zyryn\" with action \"Open App → Zyryn\" if your Zyryn version uses a different scheme.")
                            .font(.system(size: 11)).foregroundStyle(palette.secondaryText)
                        Button("Reset Default Shortcuts") { env.library.resetShortcutsToDefaults() }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.accent)
                    }
                }

                // Charger Automation Tip & Safety
                OEMCard(palette: palette) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Auto-Launch With Car Charger (Shortcuts)").font(.system(size: 16, weight: .bold)).foregroundStyle(palette.primaryText)
                        Text("Shortcuts → Automation → + → Charger Is Connected → Run Immediately → Open App → ALTIMA OS.")
                            .font(.system(size: 12, design: .monospaced)).foregroundStyle(palette.secondaryText)
                        Text(env.l10n.mountSafetyNote).font(.system(size: 12)).foregroundStyle(.orange)
                    }
                }

                // Bluetooth Remote & Shortcuts Tester
                OEMCard(palette: palette) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Bluetooth Remote & Keyboard Shortcuts")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(palette.primaryText)
                            Text("Test paired media remotes or view in-app keyboard shortcuts.")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.secondaryText)
                        }
                        Spacer()
                        Button("Open Tester") { env.activeSection = .remote }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.border, lineWidth: 1))
                    }
                }

                // About & Reset
                OEMCard(palette: palette) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("ALTIMA OS v0.3.0").font(.system(size: 16, weight: .bold)).foregroundStyle(palette.primaryText)
                            Text("Independent open-source project. Not affiliated with Nissan or Apple.")
                                .font(.system(size: 12)).foregroundStyle(palette.secondaryText)
                        }
                        Spacer()
                        Button("Reset All Local Data") { showResetConfirm = true }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.red.opacity(0.14)))
                    }
                }
            }
            .padding(18)
        }
        .onAppear {
            if let z = env.library.shortcuts.first(where: { $0.name == "Zyryn" }) {
                zyrynCustomScheme = z.primaryURL
            }
        }
        .alert("Reset All Local Data?", isPresented: $showResetConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) { env.resetAllData() }
        }
    }

    private func zyrynPresetButton(_ title: String, url: String, palette: AltimaPalette) -> some View {
        let isSelected = zyrynCustomScheme == url
        return Button {
            zyrynCustomScheme = url
            if let idx = env.library.shortcuts.firstIndex(where: { $0.name.lowercased() == "zyryn" }) {
                env.library.shortcuts[idx].primaryURL = url
            }
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(isSelected ? .white : palette.primaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 10).fill(isSelected ? palette.accent : palette.surfaceElevated))
        }
        .buttonStyle(.plain)
    }
}
