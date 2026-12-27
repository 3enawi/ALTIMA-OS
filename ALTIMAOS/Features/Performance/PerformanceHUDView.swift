import SwiftUI

public struct PerformanceHUDView: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var confirmReset = false

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CockpitHeading(title: env.translated("الرحلة", "Trip"), detail: signalName,
                               icon: "gauge.with.dots.needle.50percent", palette: env.palette)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 18) {
                        speedPanel.frame(minWidth: 330)
                        roadMetrics.frame(minWidth: 320)
                    }
                    VStack(spacing: 18) {
                        speedPanel
                        roadMetrics
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .alert(env.translated("تصفير بيانات الرحلة؟", "Reset trip measurements?"), isPresented: $confirmReset) {
            Button(env.translated("إلغاء", "Cancel"), role: .cancel) {}
            Button(env.translated("تصفير", "Reset"), role: .destructive) { env.location.resetTrip() }
        }
    }

    private var signalName: String {
        switch env.location.source {
        case .simulatedDrive: return env.translated("محاكاة القيادة", "Drive simulation")
        case .unavailable: return env.translated("بانتظار الموقع", "Waiting for a location fix")
        case .iphoneBridge: return env.translated("موقع الآيفون", "iPhone GPS")
        default: return env.translated("موقع الآيباد", "iPad location")
        }
    }

    private var speedPanel: some View {
        let p = env.palette
        return OEMCard(palette: p, padding: 24) {
            VStack(alignment: .leading, spacing: 10) {
                Text(env.translated("السرعة التقديرية", "Estimated speed"))
                    .foregroundStyle(p.secondaryText).font(.headline)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(env.location.source == .unavailable ? "—" : String(format: "%.0f", env.location.currentSpeedKMH))
                        .font(.system(size: 86, weight: .semibold)).monospacedDigit()
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Text(env.l10n.kmhUnit).foregroundStyle(p.secondaryText).font(.headline)
                }
                Divider()
                Button { env.showFullScreenHUD = true } label: {
                    Label(env.translated("عداد ملء الشاشة", "Full-screen speed"), systemImage: "arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(CockpitButtonStyle(palette: p))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var roadMetrics: some View {
        let p = env.palette
        return OEMCard(palette: p, padding: 22) {
            VStack(alignment: .leading, spacing: 18) {
                Text(env.translated("الرحلة الحالية", "Current trip")).font(.title3.weight(.semibold))
                LabeledContent(env.translated("المسافة", "Distance"),
                               value: String(format: "%.1f %@", env.location.tripDistanceKM, env.translated("كم", "km")))
                LabeledContent(env.translated("أعلى سرعة", "Peak speed"),
                               value: String(format: "%.0f %@", env.location.maxSpeedKMH, env.l10n.kmhUnit))
                LabeledContent(env.translated("الاتجاه", "Heading"),
                               value: env.location.source == .unavailable ? "—" : String(format: "%.0f°", env.location.headingDegrees))
                Divider()
                ViewThatFits(in: .horizontal) {
                    HStack { tripActions }
                    VStack(alignment: .leading) { tripActions }
                }
                ParkingSpotControls()
            }
        }
    }

    @ViewBuilder
    private var tripActions: some View {
        Button(env.translated("تصفير الرحلة", "Reset trip")) { confirmReset = true }
        Button(env.translated("أدوات القياس", "Measurement tools")) { env.activeSection = .diagnostics }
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
                Text(env.location.source == .unavailable ? "—" : String(format: "%.0f", env.location.currentSpeedKMH))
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
