import SwiftUI

public struct TopStatusBarView: View {
    @ObservedObject var env: AppEnvironment
    let palette: AltimaPalette
    let l10n: L10n

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            HStack(spacing: 14) {
                Text("ALTIMA OS")
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(palette.primaryText)

                Text(timeString(for: context.date))
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(palette.primaryText)

                Text(dateString(for: context.date))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.secondaryText)

                Spacer()

                // Live Audio Route
                OEMStatusPill(
                    icon: env.audio.isAUXConnected ? "cable.connector" : (env.audio.isBluetoothAudio ? "wave.3.right" : "speaker.wave.2.fill"),
                    text: env.audio.currentRouteDescription,
                    tint: env.audio.isAUXConnected ? .green : palette.secondaryText,
                    palette: palette
                )

                // Live Network
                OEMStatusPill(
                    icon: env.network.isNetworkAvailable ? "wifi" : "wifi.slash",
                    text: env.network.pathSummary,
                    tint: env.network.isNetworkAvailable ? palette.accent : .orange,
                    palette: palette
                )

                // ALTIMA Link Companion state (honest — never fakes CarPlay)
                if let peer = env.linkServer.connectedPeerName {
                    OEMStatusPill(
                        icon: "iphone.radiowaves.left.and.right",
                        text: peer,
                        tint: .green,
                        palette: palette
                    )
                }

                // Battery
                let pct = env.health.batteryLevelPercent
                OEMStatusPill(
                    icon: env.health.isCharging ? "battery.100percent.bolt" : "battery.75percent",
                    text: pct >= 0 ? "\(pct)%" : "--%",
                    tint: env.health.isCharging ? .green : (pct >= 0 && pct <= 20 ? .red : palette.primaryText),
                    palette: palette
                )

                // Voice button
                Button {
                    env.voice.toggleListening(preferArabic: env.language == .arabic)
                } label: {
                    Image(systemName: env.voice.isListening ? "mic.fill" : "mic")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(env.voice.isListening ? palette.accent : palette.primaryText)
                        .frame(width: 44, height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(env.voice.isListening ? palette.accent.opacity(0.2) : palette.surfaceElevated)
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                        )
                }
                .accessibilityLabel(l10n.voiceCmd)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(palette.background.opacity(0.95))
            .overlay(alignment: .bottom) {
                Rectangle().fill(palette.border).frame(height: 1)
            }
        }
    }

    private func timeString(for date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df.string(from: date)
    }

    private func dateString(for date: Date) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: env.language == .arabic ? "ar" : "en_US")
        df.dateFormat = "EEE d MMM"
        return df.string(from: date).uppercased()
    }
}
