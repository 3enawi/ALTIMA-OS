import SwiftUI
import UIKit

public struct DiagnosticsCenterView: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var copiedBanner = false
    @State private var showingSensors = false

    public var body: some View {
        let palette = env.palette

        VStack(spacing: 14) {
            CockpitHeading(title: env.translated("التشخيص", "Diagnostics"), detail: env.translated("اختبار الاتصال والأداء", "Connection and performance tools"),
                           icon: "waveform.path.ecg", palette: palette)
            // Live Hardware & Network Metrics Grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                statCard("Device", "\(env.health.deviceModel) · \(env.health.systemVersion)", palette: palette)
                statCard("Memory (RAM)", String(format: "%.1f MB", env.health.residentMemoryMB), palette: palette)
                statCard("Thermal / Batt", "\(env.health.thermalLabel) · \(env.health.batteryLevelPercent >= 0 ? "\(env.health.batteryLevelPercent)%" : "--")", palette: palette)
                statCard("Network / BT", "\(env.network.pathSummary) · \(env.bluetooth.stateDescription)", palette: palette)
            }

            HStack(spacing: 10) {
                Button { env.runCapabilityProbe() } label: {
                    Label("Run Capability Probe", systemImage: "play.circle.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(palette.accent))
                }
                Button { env.location.toggleSimulatedDrive() } label: {
                    Label(env.location.isSimulatingDrive ? "Stop Sim" : "Test Drive Sim", systemImage: "steeringwheel")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(env.location.isSimulatingDrive ? .black : .orange)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(env.location.isSimulatingDrive ? Color.orange : palette.surfaceElevated))
                }
                Button {
                    UIPasteboard.general.string = env.logger.exportRedactedReport(maskIPv4: true)
                    copiedBanner = true
                } label: {
                    Label(copiedBanner ? "Copied!" : "Copy Redacted Logs", systemImage: "doc.on.doc")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                }
                Button { env.logger.clear() } label: {
                    Label("Clear Logs", systemImage: "trash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                }
                Button(env.translated("أدوات القياس", "Sensors")) { showingSensors = true }
                    .buttonStyle(CockpitButtonStyle(palette: palette))
                Spacer()
                Text("TCP Probe: \(env.network.localListenerProbeStatus)")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(palette.secondaryText)
            }

            OEMCard(palette: palette, padding: 12) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(env.logger.entries.reversed()) { entry in
                            Text(entry.formattedLine)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(entry.level == "ERROR" ? .red : (entry.level == "WARN" ? .orange : palette.secondaryText))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
        .padding(18)
        .sheet(isPresented: $showingSensors) {
            NavigationStack {
                Form {
                    Section(env.translated("قياس الحركة", "Motion readings")) {
                        LabeledContent(env.translated("عرضي", "Lateral"), value: String(format: "%.2f g", env.location.gForceLateral))
                        LabeledContent(env.translated("طولي", "Longitudinal"), value: String(format: "%.2f g", env.location.gForceLongitudinal))
                        LabeledContent(env.translated("الذروة", "Peak"), value: String(format: "%.2f g", env.location.peakGForce))
                        Button(env.translated("معايرة", "Calibrate")) { env.location.calibrateGForce() }
                    }
                    Section("0–100 km/h") {
                        Text(env.translated("قياس تقريبي من GPS لمسار مغلق.", "GPS estimate for closed courses."))
                            .font(.subheadline).foregroundStyle(.secondary)
                        if env.location.accelTimerRunning {
                            Text(String(format: "%.2f s", env.location.currentAccelElapsed))
                        } else if env.location.accelTimerArmed {
                            Text(env.translated("بانتظار الحركة", "Waiting for movement"))
                        } else if let result = env.location.lastZeroToHundredSeconds {
                            Text(String(format: "%.2f s", result))
                        }
                        if env.location.accelTimerArmed || env.location.accelTimerRunning {
                            Button(env.translated("إلغاء القياس", "Cancel timing")) { env.location.cancelAccelTimer() }
                        } else {
                            Button(env.translated("تهيئة المؤقت", "Arm timer")) { env.location.armAccelTimer() }
                                .disabled(env.location.source == .unavailable || env.location.source == .simulatedDrive)
                        }
                    }
                }
                .navigationTitle(env.translated("أدوات القياس", "Sensors"))
                .toolbar { Button(env.translated("تم", "Done")) { showingSensors = false } }
            }
            .onAppear { env.location.startMotionUpdates(thermalState: env.health.thermalState) }
            .onDisappear { env.location.stopMotionUpdates() }
        }
    }

    private func statCard(_ title: String, _ value: String, palette: AltimaPalette) -> some View {
        OEMCard(palette: palette, padding: 12, cornerRadius: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 10, weight: .bold)).foregroundStyle(palette.secondaryText)
                Text(value).font(.system(size: 13, weight: .bold)).foregroundStyle(palette.primaryText).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
