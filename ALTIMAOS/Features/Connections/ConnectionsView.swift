import SwiftUI

public struct ConnectionsView: View {
    @EnvironmentObject var env: AppEnvironment

    public var body: some View {
        let p = env.palette
        let connected = env.linkServer.connectedPeerName != nil

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CockpitHeading(title: env.translated("ربط الهاتف", "Phone connection"),
                               detail: env.translated("الموقع والريموت وإرسال الوجهات", "Location, remote control and destinations"),
                               icon: "iphone.radiowaves.left.and.right", palette: p)

                OEMCard(palette: p, padding: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        Label(env.linkServer.connectedPeerName ?? env.translated("بانتظار الهاتف", "Waiting for your phone"),
                              systemImage: connected ? "checkmark.circle.fill" : "iphone")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(connected ? Color.green : p.primaryText)

                        if !connected {
                            Text(env.translated(
                                "افتح ALTIMA Link على الآيفون واختر الآيباد. إذا ما ظهر، وصّل الجهازين على نفس الشبكة أو نقطة الاتصال واسمح بالوصول للشبكة المحلية.",
                                "Open ALTIMA Link on your iPhone and select the iPad. If it does not appear, put both devices on the same Wi-Fi or hotspot and allow Local Network access."
                            ))
                            .foregroundStyle(p.secondaryText)
                            Button(env.translated("إعادة البحث", "Restart discovery")) {
                                env.linkServer.stop()
                                env.linkServer.start()
                                env.linkServer.connectToHotspotHostIfNeeded(localIPv4: env.network.primaryIPv4)
                            }
                            .buttonStyle(CockpitButtonStyle(palette: p, primary: true))
                        } else {
                            Label(locationStatus, systemImage: "location.fill")
                                .foregroundStyle(p.secondaryText)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                OEMCard(palette: p, padding: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label(env.translated("خرج الصوت", "Audio output"), systemImage: "speaker.wave.2")
                            .font(.headline)
                        Text(env.audio.currentRouteDescription).foregroundStyle(p.secondaryText)
                        Text(env.translated("اختر AUX من مسجل السيارة عند توصيل الآيباد.", "Select AUX on the car stereo when the iPad is connected."))
                            .font(.subheadline).foregroundStyle(p.secondaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                DisclosureGroup(env.translated("تفاصيل الشبكة", "Network details")) {
                    VStack(alignment: .leading, spacing: 12) {
                        LabeledContent(env.translated("الاتصال", "Transport"), value: env.linkServer.activeTransportLabel)
                        LabeledContent("IP", value: env.network.primaryIPv4 ?? "—")
                        LabeledContent(env.translated("حزم الموقع", "Location packets"), value: "\(env.linkServer.receivedPacketCount)")
                        Button(env.translated("فتح التشخيص", "Open diagnostics")) { env.activeSection = .diagnostics }
                            .buttonStyle(CockpitButtonStyle(palette: p))
                    }
                    .padding(.top, 12)
                }
                .padding(18)
                .background(p.surface, in: RoundedRectangle(cornerRadius: 14))
            }
            .frame(maxWidth: 780)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    private var locationStatus: String {
        switch env.location.source {
        case .simulatedDrive: return env.translated("محاكاة القيادة مفعّلة", "Drive simulation active")
        case .iphoneBridge: return env.translated("موقع الآيفون نشط", "iPhone location active")
        default: return env.translated("بانتظار موقع الآيفون", "Waiting for iPhone location")
        }
    }
}
