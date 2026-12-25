import MapKit
import SwiftUI

public struct HomeDashboardView: View {
    @EnvironmentObject var env: AppEnvironment

    public var body: some View {
        let palette = env.palette
        let l10n = env.l10n

        GeometryReader { geo in
            let isCompact = geo.size.height < 640
            VStack(spacing: 16) {
                HStack(spacing: 16) {
                    // Hero Navigation Preview Card (~58% width)
                    ZStack(alignment: .bottomLeading) {
                        DarkMapKitView(
                            coordinate: env.location.currentCoordinate,
                            destination: env.selectedDestination,
                            route: nil,
                            followUser: true,
                            isInteractive: false
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                        LinearGradient(
                            colors: [.clear, Color.black.opacity(0.75)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .allowsHitTesting(false)

                        HStack(alignment: .bottom) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(l10n.navigation)
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(.white)
                                Text(env.location.sourceLabel)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Color(white: 0.78))
                            }
                            Spacer()
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text("\(Int(env.location.currentSpeedKMH.rounded()))")
                                    .font(.system(size: 38, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                Text(l10n.kmhUnit)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(palette.accent)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .padding(18)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(palette.border, lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { env.activeSection = .navigation }

                    // Right Column (~40% width)
                    VStack(spacing: 16) {
                        // Now Playing Card
                        OEMCard(palette: palette) {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack {
                                    Text(l10n.nowPlaying)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(palette.primaryText)
                                    Spacer()
                                    Text(env.audio.selectedPreset.rawValue)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(palette.accent)
                                }

                                HStack(spacing: 14) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(palette.surfaceElevated)
                                            .frame(width: 66, height: 66)
                                        Image(systemName: "opticaldisc.fill")
                                            .font(.system(size: 30))
                                            .foregroundStyle(palette.accent)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(env.audio.currentAudioTitle)
                                            .font(.system(size: 16, weight: .semibold))
                                            .foregroundStyle(palette.primaryText)
                                            .lineLimit(1)
                                        Text(env.audio.currentRouteDescription)
                                            .font(.system(size: 12))
                                            .foregroundStyle(palette.secondaryText)
                                    }
                                    Spacer()
                                }

                                HStack(spacing: 22) {
                                    Spacer()
                                    Button {
                                        env.handleRemoteCommand(CinemaRemoteCommand(kind: .previousEpisode))
                                    } label: {
                                        Image(systemName: "backward.fill")
                                            .font(.system(size: 20))
                                            .foregroundStyle(palette.primaryText)
                                            .frame(width: 48, height: 48)
                                    }
                                    Button {
                                        env.audio.togglePlayPause()
                                    } label: {
                                        Image(systemName: env.audio.isPlayingLocalAudio ? "pause.fill" : "play.fill")
                                            .font(.system(size: 24))
                                            .foregroundStyle(palette.isDark ? Color.black : Color.white)
                                            .frame(width: 58, height: 58)
                                            .background(Circle().fill(palette.primaryText))
                                    }
                                    Button {
                                        env.handleRemoteCommand(CinemaRemoteCommand(kind: .nextEpisode))
                                    } label: {
                                        Image(systemName: "forward.fill")
                                            .font(.system(size: 20))
                                            .foregroundStyle(palette.primaryText)
                                            .frame(width: 48, height: 48)
                                    }
                                    Spacer()
                                }
                            }
                        }

                        // Honest Connections / AirPlay / Direct CarPlay Status Card
                        OEMCard(palette: palette) {
                            HStack(spacing: 14) {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 8) {
                                        Circle()
                                            .fill(env.linkServer.connectedPeerName != nil ? Color.green : Color.orange)
                                            .frame(width: 10, height: 10)
                                        Text(env.linkServer.connectedPeerName != nil ? "ALTIMA Link Connected" : l10n.airplayHonestTitle)
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundStyle(palette.primaryText)
                                            .lineLimit(1)
                                    }
                                    Text(
                                        env.linkServer.connectedPeerName != nil
                                            ? env.linkServer.lastMessageSummary
                                            : l10n.directCarPlayBlocked
                                    )
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.secondaryText)
                                    .lineLimit(2)
                                }
                                Spacer()
                                Button {
                                    env.activeSection = .connections
                                } label: {
                                    Text(env.language == .arabic ? "فتح" : "Open")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 12)
                                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.surfaceElevated))
                                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                                }
                            }
                        }
                    }
                    .frame(width: max(300, geo.size.width * 0.39))
                }
                .frame(maxHeight: .infinity)

                // Bottom Row
                HStack(spacing: 16) {
                    // Parked Cinema Hero Tile
                    Button {
                        env.activeSection = .cinema
                    } label: {
                        OEMCard(palette: palette, padding: isCompact ? 14 : 18) {
                            HStack(spacing: 16) {
                                Image(systemName: "film.stack.fill")
                                    .font(.system(size: 32))
                                    .foregroundStyle(palette.accent)
                                    .frame(width: 56, height: 56)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(palette.surfaceElevated))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(l10n.cinema)
                                        .font(.system(size: 17, weight: .bold))
                                        .foregroundStyle(palette.primaryText)
                                    Text("Zyryn · YouTube · Netflix · Local Movies · Wi-Fi Drop")
                                        .font(.system(size: 12))
                                        .foregroundStyle(palette.secondaryText)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(env.language == .arabic ? "وقوف فقط" : "PARKED ONLY")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(Color.orange.opacity(0.16)))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)

                    // Quick Controls
                    OEMCard(palette: palette, padding: isCompact ? 14 : 18) {
                        HStack(spacing: 12) {
                            quickAction(icon: "circle.lefthalf.filled", title: l10n.dayNight, palette: palette) {
                                env.appearanceMode = (env.appearanceMode == .night) ? .day : .night
                            }
                            quickAction(icon: "sun.min.fill", title: l10n.ultraDim, palette: palette) {
                                env.dimLevel = env.dimLevel > 0.1 ? 0.0 : 0.48
                            }
                            quickAction(icon: "rectangle.portrait.on.rectangle.portrait.angled.fill", title: l10n.hudMode, palette: palette) {
                                env.showFullScreenHUD = true
                            }
                            quickAction(icon: "appletvremote.gen4.fill", title: l10n.remote, palette: palette) {
                                env.activeSection = .remote
                            }
                        }
                    }
                    .frame(width: max(300, geo.size.width * 0.39))
                }
                .frame(height: isCompact ? 96 : 112)
            }
            .padding(18)
        }
    }

    private func quickAction(icon: String, title: String, palette: AltimaPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundStyle(palette.primaryText)
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.surfaceElevated))
        }
        .buttonStyle(.plain)
    }
}
