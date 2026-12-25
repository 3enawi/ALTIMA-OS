import SwiftUI

public struct ConnectionsView: View {
    @EnvironmentObject var env: AppEnvironment

    public var body: some View {
        let palette = env.palette

        ScrollView {
            VStack(spacing: 16) {
                // Card 1: ALTIMA Link Native Companion
                OEMCard(palette: palette) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: "iphone.radiowaves.left.and.right")
                                .font(.system(size: 26))
                                .foregroundStyle(env.linkServer.connectedPeerName != nil ? .green : palette.accent)
                            VStack(alignment: .leading) {
                                Text("ALTIMA Link — Native Companion")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(palette.primaryText)
                                Text("Service: \(AltimaLinkConstants.serviceType) · Port \(env.linkServer.listeningPort)")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(palette.secondaryText)
                            }
                            Spacer()
                            Button(env.linkServer.isRunning ? "Restart" : "Start") {
                                env.linkServer.stop()
                                env.linkServer.start()
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(palette.accent))
                        }

                        HStack(spacing: 12) {
                            infoChip("Transport", env.linkServer.activeTransportLabel, palette: palette)
                            infoChip("State", env.linkServer.stateMachine.currentState.rawValue, palette: palette)
                            infoChip("iPad IP", env.network.primaryIPv4 ?? "Unavailable", palette: palette)
                            infoChip("Peer", env.linkServer.connectedPeerName ?? "Searching...", palette: palette)
                            infoChip("Packets", "\(env.linkServer.receivedPacketCount)", palette: palette)
                        }
                        Text("Layers: 1) Multipeer P2P (Hotspot & Offline Ready) · 2) Hotspot Direct (172.20.10.1:47822) · 3) LAN Bonjour (_altimalink._tcp)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.secondaryText)
                    }
                }

                // Card 2: AirPlay Receiver / Mirroring (Honest Label)
                OEMCard(palette: palette) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "airplayvideo")
                                .font(.system(size: 24))
                                .foregroundStyle(.orange)
                            Text("AirPlay Receiver — Screen Mirroring (Not Native CarPlay)")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(palette.primaryText)
                        }
                        Text(env.language == .arabic
                             ? "بث AirPlay يعرض شاشة الآيفون مطابقة (بما فيها Google Maps) بدون لمس راجع، ولا يتضمن Apple CarPlay الأصلي. يجب استخدام مستقبل AirPlay خارجي أو ميزة النظام إن توفرت."
                             : "AirPlay mirrors your iPhone screen (including Google Maps) one-way with no touch-back and is NOT native Apple CarPlay. DRM apps such as Netflix cannot be mirrored.")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.secondaryText)
                    }
                }

                // Card 3: Direct Wireless CarPlay Research & Gates A–J
                OEMCard(palette: palette) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(.red)
                            VStack(alignment: .leading) {
                                Text("Direct Wireless CarPlay Receiver — BLOCKED on Stock iPadOS")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(palette.primaryText)
                                Text(env.carPlayResearch.unavailabilityReason ?? "")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.secondaryText)
                            }
                            Spacer()
                            Button("Run Probe") {
                                env.runCapabilityProbe()
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.border, lineWidth: 1))
                        }

                        ForEach(env.carPlayResearch.gates) { gate in
                            HStack(spacing: 12) {
                                Text("Gate \(gate.id)")
                                    .font(.system(size: 12, weight: .black, design: .monospaced))
                                    .foregroundStyle(palette.primaryText)
                                    .frame(width: 58, alignment: .leading)
                                Text(gate.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(palette.primaryText)
                                Spacer()
                                Text(gate.evidence)
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.secondaryText)
                                    .lineLimit(1)
                                Text(gate.status)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(gateColor(gate.status))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(gateColor(gate.status).opacity(0.16)))
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
            }
            .padding(18)
        }
    }

    private func infoChip(_ label: String, _ value: String, palette: AltimaPalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 10, weight: .bold)).foregroundStyle(palette.secondaryText)
            Text(value).font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(palette.primaryText)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
    }

    private func gateColor(_ status: String) -> Color {
        switch status {
        case "PASS": return .green
        case "PENDING": return .orange
        default: return .red
        }
    }
}
