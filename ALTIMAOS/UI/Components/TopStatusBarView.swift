import SwiftUI

/// Razor-thin 42pt Matte Pitch-Black Top Instrument Strip (precision tabular monospace readouts).
public struct TopStatusBarView: View {
    @ObservedObject var env: AppEnvironment
    let palette: AltimaPalette
    let l10n: L10n

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            HStack(spacing: 14) {
                HStack(spacing: 8) {
                    Rectangle()
                        .fill(palette.accent)
                        .frame(width: 3, height: 14)
                    Text("ALTIMA")
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .tracking(3)
                        .foregroundStyle(palette.primaryText)
                }

                divider

                Text(timeString(for: context.date))
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(palette.primaryText)

                Text(dateString(for: context.date))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.secondaryText)

                if let temp = env.weather.temperatureC {
                    divider
                    HStack(spacing: 4) {
                        Image(systemName: env.weather.symbolName)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.primaryText)
                        Text("\(temp)°")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.primaryText)
                    }
                }

                Spacer()

                // Compact hairline telemetry strip (zero bloated bubble pills)
                HStack(spacing: 12) {
                    statusToken(
                        icon: env.audio.isAUXConnected ? "cable.connector" : (env.audio.isBluetoothAudio ? "wave.3.right" : "speaker.wave.2"),
                        text: env.audio.isAUXConnected ? "AUX" : (env.audio.isBluetoothAudio ? "BT" : "SPK"),
                        tint: env.audio.isAUXConnected ? .green : palette.secondaryText
                    )

                    divider

                    statusToken(
                        icon: env.linkServer.connectedPeerName != nil ? "iphone.radiowaves.left.and.right" : (env.network.isNetworkAvailable ? "wifi" : "wifi.slash"),
                        text: env.linkServer.connectedPeerName != nil ? env.linkServer.activeTransportLabel.uppercased() : env.network.pathSummary.uppercased(),
                        tint: env.linkServer.connectedPeerName != nil ? .green : (env.network.isNetworkAvailable ? palette.secondaryText : .orange)
                    )

                    divider

                    let pct = env.health.batteryLevelPercent
                    statusToken(
                        icon: env.health.isCharging ? "battery.100percent.bolt" : "battery.75percent",
                        text: pct >= 0 ? "\(pct)%" : "--%",
                        tint: env.health.isCharging ? .green : (pct >= 0 && pct <= 20 ? .red : palette.primaryText)
                    )
                }

                divider

                Button {
                    env.voice.toggleListening(preferArabic: env.language == .arabic)
                } label: {
                    Image(systemName: env.voice.isListening ? "mic.fill" : "mic")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(env.voice.isListening ? palette.accent : palette.primaryText)
                        .frame(width: 30, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(env.voice.isListening ? palette.accent.opacity(0.22) : palette.surface)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.voiceCmd)
            }
            .padding(.horizontal, 16)
            .frame(height: 42)
            .background(palette.background)
            .overlay(alignment: .bottom) {
                Rectangle().fill(palette.border).frame(height: 0.75)
            }
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(palette.border)
            .frame(width: 1, height: 14)
    }

    private func statusToken(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)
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
