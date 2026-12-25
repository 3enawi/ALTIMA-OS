import SwiftUI

public struct PerformanceHUDView: View {
    @EnvironmentObject var env: AppEnvironment

    public var body: some View {
        let palette = env.palette
        let l10n = env.l10n

        VStack(spacing: 16) {
            HStack(spacing: 16) {
                // Digital Speedometer + Compass + Source
                OEMCard(palette: palette) {
                    VStack(spacing: 10) {
                        Text(env.location.sourceLabel.uppercased())
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.5)
                            .foregroundStyle(palette.secondaryText)
                        Text("\(Int(env.location.currentSpeedKMH.rounded()))")
                            .font(.system(size: 104, weight: .black, design: .rounded))
                            .foregroundStyle(palette.primaryText)
                            .monospacedDigit()
                        Text(l10n.kmhUnit)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(palette.accent)
                        HStack(spacing: 24) {
                            metricBox("HEADING", String(format: "%.0f°", env.location.headingDegrees), palette: palette)
                            metricBox("TRIP", String(format: "%.2f km", env.location.tripDistanceKM), palette: palette)
                            metricBox("MAX", String(format: "%.0f km/h", env.location.maxSpeedKMH), palette: palette)
                        }
                        HStack(spacing: 12) {
                            Button {
                                env.showFullScreenHUD = true
                            } label: {
                                Label(l10n.hudMode, systemImage: "rectangle.portrait.on.rectangle.portrait.angled.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 12)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(palette.accent))
                            }
                            Button {
                                env.location.resetTrip()
                            } label: {
                                Text(env.language == .arabic ? "تصفير الرحلة" : "Reset Trip")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(palette.primaryText)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceElevated))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // G-Force Meter + 0-100 km/h GPS Timer
                VStack(spacing: 16) {
                    OEMCard(palette: palette) {
                        VStack(spacing: 10) {
                            HStack {
                                Text("G-FORCE METER")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(palette.primaryText)
                                Spacer()
                                Button("Calibrate") {
                                    env.location.calibrateGForce()
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.accent)
                            }
                            ZStack {
                                Circle().strokeBorder(palette.border, lineWidth: 1.5).frame(width: 180, height: 180)
                                Circle().strokeBorder(palette.border.opacity(0.6), lineWidth: 1).frame(width: 120, height: 120)
                                Circle().strokeBorder(palette.border.opacity(0.4), lineWidth: 1).frame(width: 60, height: 60)
                                Rectangle().fill(palette.border.opacity(0.5)).frame(width: 180, height: 1)
                                Rectangle().fill(palette.border.opacity(0.5)).frame(width: 1, height: 180)
                                Circle()
                                    .fill(palette.accent)
                                    .frame(width: 16, height: 16)
                                    .offset(
                                        x: max(-80, min(80, env.location.gForceLateral * 65)),
                                        y: max(-80, min(80, env.location.gForceLongitudinal * 65))
                                    )
                            }
                            Text(String(format: "Peak: %.2f G · Live from iPad CoreMotion", env.location.peakGForce))
                                .font(.system(size: 11))
                                .foregroundStyle(palette.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    OEMCard(palette: palette) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("0 → 100 km/h GPS Timer")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(palette.primaryText)
                            Text(env.language == .arabic
                                 ? "يقيس عبر GPS فقط — للاستخدام في الأماكن المغلقة والآمنة فقط."
                                 : "GPS-based estimate only — closed/safe areas only.")
                                .font(.system(size: 11))
                                .foregroundStyle(.orange)
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(timerDisplayText)
                                    .font(.system(size: 36, weight: .black, design: .monospaced))
                                    .foregroundStyle(palette.primaryText)
                                Text("s")
                                    .foregroundStyle(palette.accent)
                                Spacer()
                                if env.location.accelTimerArmed || env.location.accelTimerRunning {
                                    Button("Cancel") { env.location.cancelAccelTimer() }
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange))
                                } else {
                                    Button("Arm Timer") { env.location.armAccelTimer() }
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(palette.accent))
                                }
                            }
                        }
                    }
                }
                .frame(width: 360)
            }
            Text(env.language == .arabic
                 ? "تنبيه: السرعة من إشارة الـ GPS وليس من كمبيوتر السيارة (CAN-Bus)."
                 : "Note: Speed and trip values are derived from GPS, not vehicle CAN-bus.")
                .font(.system(size: 11))
                .foregroundStyle(palette.secondaryText)
        }
        .padding(18)
        .onAppear {
            env.location.startMotionUpdates(thermalState: env.health.thermalState)
        }
        .onDisappear {
            env.location.stopMotionUpdates()
        }
    }

    private var timerDisplayText: String {
        if env.location.accelTimerRunning {
            return String(format: "%.2f", env.location.currentAccelElapsed)
        }
        if env.location.accelTimerArmed {
            return "ARMED"
        }
        if let last = env.location.lastZeroToHundredSeconds {
            return String(format: "%.2f", last)
        }
        return "--.--"
    }

    private func metricBox(_ title: String, _ value: String, palette: AltimaPalette) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 10, weight: .bold)).foregroundStyle(palette.secondaryText)
            Text(value).font(.system(size: 16, weight: .bold, design: .monospaced)).foregroundStyle(palette.primaryText)
        }
    }
}

public struct WindshieldHUDView: View {
    @EnvironmentObject var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @State private var mirrored = true

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 24) {
                Text("\(Int(env.location.currentSpeedKMH.rounded()))")
                    .font(.system(size: 210, weight: .black, design: .rounded))
                    .foregroundStyle(Color(red: 245 / 255, green: 247 / 255, blue: 250 / 255))
                    .monospacedDigit()
                HStack(spacing: 36) {
                    Text(env.l10n.kmhUnit.uppercased())
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(env.palette.accent)
                    Text(String(format: "%.0f°", env.location.headingDegrees))
                        .font(.system(size: 32, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(white: 0.7))
                }
            }
            .scaleEffect(x: 1, y: mirrored ? -1 : 1)

            VStack {
                HStack {
                    Button { mirrored.toggle() } label: {
                        Text(mirrored ? "Mirror: ON" : "Mirror: OFF")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.1)))
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .padding(24)
                Spacer()
            }
        }
    }
}
