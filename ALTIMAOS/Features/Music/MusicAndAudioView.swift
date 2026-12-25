import SwiftUI

public struct MusicAndAudioView: View {
    @EnvironmentObject var env: AppEnvironment

    public var body: some View {
        let palette = env.palette
        let musicTracks = env.library.items.filter { $0.kind == .audio }
        let musicShortcuts = env.library.shortcuts.filter { $0.category == "music" }

        HStack(spacing: 16) {
            // Left: Route + Local Track Player + Music Shortcuts
            VStack(spacing: 14) {
                OEMCard(palette: palette) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: env.audio.isAUXConnected ? "cable.connector" : "speaker.wave.2.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(env.audio.isAUXConnected ? .green : palette.accent)
                            VStack(alignment: .leading) {
                                Text(env.audio.currentRouteDescription)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(palette.primaryText)
                                Text("Nissan Altima 2013 AUX Output Ready")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.secondaryText)
                            }
                            Spacer()
                            Button("Refresh") { env.audio.refreshRoute() }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.accent)
                        }

                        Divider().overlay(palette.border)

                        Text(env.audio.currentAudioTitle)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                        HStack(spacing: 18) {
                            Button { env.audio.togglePlayPause() } label: {
                                Label(env.audio.isPlayingLocalAudio ? "Pause" : "Play", systemImage: env.audio.isPlayingLocalAudio ? "pause.fill" : "play.fill")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 12)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(palette.accent))
                            }
                            Button { env.audio.stopLocalAudio() } label: {
                                Image(systemName: "stop.fill")
                                    .foregroundStyle(palette.primaryText)
                                    .frame(width: 48, height: 44)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceElevated))
                            }
                        }
                    }
                }

                // External Music App Launchers
                HStack(spacing: 12) {
                    ForEach(musicShortcuts) { sc in
                        Button {
                            env.openExternalURL(primary: sc.primaryURL, fallback: sc.fallbackURL)
                        } label: {
                            OEMCard(palette: palette, padding: 14) {
                                HStack {
                                    Image(systemName: sc.iconName).foregroundStyle(palette.accent)
                                    Text(sc.name)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(palette.primaryText)
                                    Spacer()
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Local audio list
                ScrollView {
                    VStack(spacing: 8) {
                        if musicTracks.isEmpty {
                            OEMCard(palette: palette, padding: 14) {
                                Text("Add MP3 / M4A / AAC / WAV / FLAC via Wi-Fi Drop or Files.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        ForEach(musicTracks) { track in
                            Button {
                                env.audio.playLocalAudio(url: track.url, title: track.displayTitle)
                            } label: {
                                OEMCard(palette: palette, padding: 12, cornerRadius: 12) {
                                    HStack {
                                        Image(systemName: "music.note").foregroundStyle(palette.accent)
                                        Text(track.displayTitle)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(palette.primaryText)
                                            .lineLimit(1)
                                        Spacer()
                                        Image(systemName: "play.circle").foregroundStyle(palette.secondaryText)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Right: Altima AUX 5-Band EQ & Loudness Limiter
            OEMCard(palette: palette) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Altima AUX 5-Band EQ")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(palette.primaryText)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(AltimaEQPreset.allCases) { preset in
                            let selected = env.audio.selectedPreset == preset
                            Button {
                                env.audio.applyPreset(preset)
                            } label: {
                                Text(preset.rawValue)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(selected ? .white : palette.primaryText)
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(selected ? palette.accent : palette.surfaceElevated))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    ForEach(0..<5, id: \.self) { idx in
                        HStack {
                            Text(freqLabel(AudioEngineService.eqFrequencies[idx]))
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(palette.secondaryText)
                                .frame(width: 58, alignment: .leading)
                            Slider(
                                value: Binding(
                                    get: { env.audio.bandGains[idx] },
                                    set: { env.audio.bandGains[idx] = $0 }
                                ),
                                in: -10...10
                            )
                            .tint(palette.accent)
                            Text(String(format: "%+.0f dB", env.audio.bandGains[idx]))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(palette.primaryText)
                                .frame(width: 54, alignment: .trailing)
                        }
                    }

                    Toggle(isOn: Binding(
                        get: { env.audio.limiterEnabled },
                        set: { env.audio.limiterEnabled = $0 }
                    )) {
                        Text("Loudness Limiter (reduces sudden jumps)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                    }
                    .tint(palette.accent)

                    Text("Note: EQ applies to ALTIMA OS local audio engine playback. System apps use iPadOS audio directly.")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.secondaryText)
                }
            }
            .frame(width: 390)
        }
        .padding(18)
    }

    private func freqLabel(_ hz: Float) -> String {
        hz >= 1000 ? String(format: "%.1fkHz", hz / 1000) : String(format: "%.0fHz", hz)
    }
}
