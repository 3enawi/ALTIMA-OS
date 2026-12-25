import SwiftUI

public struct SettingsView: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var zyrynCustomScheme: String = "https://apps.apple.com/app/id6789322932"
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

                // Entertainment / Zyryn Custom Scheme
                OEMCard(palette: palette) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Zyryn App Link Configuration").font(.system(size: 16, weight: .bold)).foregroundStyle(palette.primaryText)
                        Text("Default uses official App Store Universal Link (no invented scheme). Update below only if Zyryn publishes a custom scheme.")
                            .font(.system(size: 12)).foregroundStyle(palette.secondaryText)
                        HStack {
                            TextField("https://apps.apple.com/app/id6789322932", text: $zyrynCustomScheme)
                                .textFieldStyle(.plain)
                                .foregroundStyle(palette.primaryText)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                                .textInputAutocapitalization(.never)
                            Button("Save") {
                                if let idx = env.library.shortcuts.firstIndex(where: { $0.name == "Zyryn" }) {
                                    env.library.shortcuts[idx].primaryURL = zyrynCustomScheme.trimmingCharacters(in: .whitespaces)
                                }
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(palette.accent))
                        }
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

                // About & Reset
                OEMCard(palette: palette) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("ALTIMA OS v0.1.0").font(.system(size: 16, weight: .bold)).foregroundStyle(palette.primaryText)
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
}
