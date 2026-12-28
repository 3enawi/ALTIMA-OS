import MapKit
import SwiftUI
import UIKit

public struct LinkHomeView: View {
    @StateObject private var client = AltimaLinkClient()
    @StateObject private var gps = PhoneGPSBroadcaster()

    @State private var manualIP = ""
    @State private var tab = 0
    @State private var advanced = false
    @State private var showLogs = false
    @State private var seekPosition = 0.0
    @State private var seeking = false
    @AppStorage("link.autoShareLocation") private var autoShareLocation = true
    @State private var castURL = ""
    @State private var castTitle = ""
    @State private var placeQuery = ""
    @State private var placeResults: [MKMapItem] = []

    private let bg = Color(red: 11 / 255, green: 13 / 255, blue: 16 / 255)
    private let card = Color(red: 21 / 255, green: 24 / 255, blue: 30 / 255)
    private let accent = Color(red: 224 / 255, green: 58 / 255, blue: 62 / 255)

    public var body: some View {
        TabView(selection: $tab) {
            connectTab
                .tabItem { Label("Car", systemImage: "car.side.fill") }.tag(0)
            remoteTab
                .tabItem { Label("Remote", systemImage: "appletvremote.gen4.fill") }.tag(1)
            castTab
                .tabItem { Label("Send", systemImage: "square.and.arrow.up") }.tag(2)
        }
        .sheet(isPresented: $showLogs) { diagnosticsTab }
        .tint(accent)
        .preferredColorScheme(.dark)
        .onAppear {
            gps.onTelemetry = { payload in
                client.send(.telemetry(payload), reliable: false)
            }
            gps.onHeading = { deg in
                client.send(.heading(deg), reliable: false)
            }
            client.startDiscovery()
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--ci-autoconnect-localhost") {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    client.connectManually(host: "127.0.0.1", port: AltimaLinkConstants.defaultPort)
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    if client.connectedHostName == nil {
                        client.connectManually(host: "127.0.0.1", port: AltimaLinkConstants.defaultPort)
                    }
                }
            }
            if args.contains("--ci-sim-drive") {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    gps.startSimulatedDrive()
                }
            }
        }
        .onChange(of: client.incomingDestination) { _, destination in
            if destination != nil { tab = 2 }
        }
        .onChange(of: client.connectedHostName) { _, host in
            if host == nil {
                if gps.isBroadcasting { gps.toggle() }
            } else if autoShareLocation && !gps.isSimulatingDrive && !gps.isBroadcasting &&
                        gps.authorizationStatus != .denied && gps.authorizationStatus != .restricted {
                gps.start()
            }
        }
    }

    private var connectTab: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    connectionHeader
                    if client.connectedHostName == nil {
                        discoveryList
                    } else {
                        locationSharing
                        HStack(spacing: 12) {
                            action("Remote", icon: "appletvremote.gen4.fill") { tab = 1 }
                            action("Send destination", icon: "mappin") { tab = 2 }
                        }
                    }
                    if let spot = client.parkingSpot,
                       let url = spot.googleDirectionsURL(startNavigation: true, walking: true) {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Saved parking spot", systemImage: "parkingsign.circle.fill").font(.headline)
                            Link("Walk to car in Google Maps", destination: url).frame(minHeight: 44)
                            Button("Remove saved spot", role: .destructive) { client.clearParkingSpot() }
                                .font(.footnote)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(card, in: RoundedRectangle(cornerRadius: 16))
                    }
                    advancedOptions
                }
                .padding(20)
                .frame(maxWidth: 590)
                .frame(maxWidth: .infinity)
            }
            .background(bg)
            .navigationTitle("ALTIMA Link")
        }
    }

    private var connectionHeader: some View {
        let connected = client.connectedHostName != nil
        return VStack(alignment: .leading, spacing: 12) {
            Text("Nissan Altima").font(.system(.largeTitle, design: .default, weight: .semibold))
            if let name = client.connectedHostName {
                Label(name, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Text("Connect to ALTIMA OS on your iPad").foregroundStyle(.secondary)
            }
            if gps.isSimulatingDrive {
                Label("Simulated location", systemImage: "steeringwheel")
                    .foregroundStyle(.orange)
            }
            if connected {
                Button("Disconnect", role: .destructive) { client.disconnect() }.font(.subheadline)
                    .frame(minHeight: 44)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(card, in: RoundedRectangle(cornerRadius: 22))
    }

    private var discoveryList: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Nearby iPads").font(.headline)
                Spacer()
                Button("Search again") { client.startDiscovery() }.frame(minHeight: 44)
            }
            if client.discoveredHeadUnits.isEmpty {
                Text("Open ALTIMA OS. If the iPad stays hidden, check Local Network permission and put both devices on the same Wi-Fi or hotspot.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(client.discoveredHeadUnits) { unit in
                Button { client.connect(to: unit) } label: {
                    HStack {
                        Image(systemName: "ipad.landscape")
                        Text(friendlyDeviceName(unit.name)).lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.forward").foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).frame(minHeight: 52)
                    .background(card, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var locationSharing: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Share live location", isOn: Binding(
                get: { gps.isBroadcasting },
                set: { requested in if requested != gps.isBroadcasting { gps.toggle() } }
            ))
            if gps.authorizationStatus == .denied || gps.authorizationStatus == .restricted {
                Button("Review location permission") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .frame(minHeight: 44)
            } else if gps.isBroadcasting {
                Text(gps.sentFixCount > 0 ? "Location sharing is on." : "Waiting for a location fix.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var advancedOptions: some View {
        DisclosureGroup("Settings and diagnostics", isExpanded: $advanced) {
            VStack(alignment: .leading, spacing: 14) {
                Toggle("Share location on connect", isOn: $autoShareLocation)
                Toggle("Simulate a drive", isOn: Binding(
                    get: { gps.isSimulatingDrive },
                    set: { enabled in if enabled != gps.isSimulatingDrive { gps.toggleSimulatedDrive() } }
                ))
                .tint(.orange)
                HStack {
                    TextField("iPad IP address", text: $manualIP).keyboardType(.numbersAndPunctuation)
                        .textFieldStyle(.roundedBorder)
                    Button("Connect") { client.connectManually(host: manualIP.trimmingCharacters(in: .whitespacesAndNewlines)) }
                        .disabled(manualIP.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Text(client.activeTransportLabel).font(.caption).foregroundStyle(.secondary)
                Button("Connection logs") { showLogs = true }.frame(minHeight: 44)
            }
            .padding(.top, 12)
        }
        .padding(16)
        .background(card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func friendlyDeviceName(_ name: String) -> String {
        name.components(separatedBy: "._altimalink.").first?
            .replacingOccurrences(of: "\\032", with: " ") ?? name
    }

    private func action(_ title: String, icon: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: icon).foregroundStyle(accent).font(.title2)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            .padding(14)
            .background(card, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private var remoteTab: some View {
        NavigationStack {
            ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 4) {
                    Text(client.lastStatus?.title ?? "Ready for Cinema Remote")
                        .font(.headline)
                        .lineLimit(1)
                    Text(client.connectedHostName == nil ? "Connect to ALTIMA OS on iPad" : (client.lastStatus?.subtitle ?? "Choose media on the iPad"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 16).fill(card))

                if let status = client.lastStatus, status.duration.isFinite, status.duration > 0 {
                    Slider(value: $seekPosition, in: 0...status.duration) { editing in
                        seeking = editing
                        if !editing { sendCmd(.seekAbsolute, num: seekPosition) }
                    }
                    .accessibilityLabel("Playback position")
                    .onChange(of: status.currentTime, initial: true) { _, value in
                        if !seeking { seekPosition = min(max(value, 0), status.duration) }
                    }
                    Text("\(mediaTime(seekPosition)) / \(mediaTime(status.duration))")
                        .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                }

                // Main transport cluster
                HStack(spacing: 10) {
                    remoteCircle("backward.end.fill") { sendCmd(.previousEpisode) }
                    remoteCircle("gobackward.10") { sendCmd(.seekDelta, num: -10) }
                    Button { sendCmd(.playPause) } label: {
                        Image(systemName: (client.lastStatus?.isPlaying == true) ? "pause.fill" : "play.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(.white)
                            .frame(width: 82, height: 82)
                            .background(Circle().fill(accent))
                    }
                    remoteCircle("goforward.10") { sendCmd(.seekDelta, num: 10) }
                    remoteCircle("forward.end.fill") { sendCmd(.nextEpisode) }
                }

                RemoteTouchpad(
                    enabled: client.connectedHostName != nil && ((client.lastStatus?.duration ?? 0) > 0 || client.lastStatus?.videoRate != nil),
                    canFillVideo: client.lastStatus?.videoFillsScreen != nil,
                    isPlaying: client.lastStatus?.isPlaying == true,
                    onTogglePlayback: { sendCmd(.playPause) },
                    onSeek: { sendCmd(.seekDelta, num: $0) },
                    onVolume: { sendCmd(.volumeDelta, num: $0) },
                    onToggleFill: { sendCmd(.toggleVideoFill) }
                )

                if let status = client.lastStatus, let rate = status.videoRate {
                    HStack(spacing: 12) {
                        Menu {
                            ForEach([0.75, 1, 1.25, 1.5, 2], id: \.self) { speed in
                                Button {
                                    sendCmd(.setVideoRate, num: speed)
                                } label: {
                                    if rate == speed {
                                        Label(speed.formatted() + "×", systemImage: "checkmark")
                                    } else {
                                        Text(speed.formatted() + "×")
                                    }
                                }
                            }
                        } label: {
                            Label(rate.formatted() + "×", systemImage: "speedometer")
                                .frame(minHeight: 44)
                        }
                        Spacer()
                        Button {
                            sendCmd(.toggleVideoFill)
                        } label: {
                            Label(status.videoFillsScreen == true ? "Fit video" : "Fill screen",
                                  systemImage: status.videoFillsScreen == true ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                .frame(minHeight: 44)
                        }
                    }
                    .disabled(client.connectedHostName == nil)
                }

                if let volume = client.lastStatus?.volume, volume.isFinite {
                    Label("Volume \(Int(min(max(volume, 0), 1) * 100))%", systemImage: "speaker.wave.2")
                        .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    remoteTile("Volume −", icon: "speaker.minus.fill") { sendCmd(.volumeDelta, num: -0.1) }
                    remoteTile("Volume +", icon: "speaker.plus.fill") { sendCmd(.volumeDelta, num: 0.1) }
                    remoteTile("Open Zyryn", icon: "play.tv") { sendCmd(.openZyryn) }
                    remoteTile("Refresh videos", icon: "arrow.clockwise") { sendCmd(.requestLibrary) }
                    remoteTile("Subtitles", icon: "captions.bubble.fill") { sendCmd(.toggleSubtitles) }
                    remoteTile("Touch Lock", icon: "lock.fill") { sendCmd(.toggleTouchLock) }
                    remoteTile("Sync -0.5s", icon: "minus.circle") { sendCmd(.subtitleOffsetDelta, num: -0.5) }
                    remoteTile("Sync +0.5s", icon: "plus.circle") { sendCmd(.subtitleOffsetDelta, num: 0.5) }
                    remoteTile("Dim +", icon: "sun.min.fill") { sendCmd(.dimDelta, num: 0.12) }
                    remoteTile("Dim -", icon: "sun.max.fill") { sendCmd(.dimDelta, num: -0.12) }
                    remoteTile("HUD Mode", icon: "rectangle.portrait.on.rectangle.portrait.angled.fill") { sendCmd(.toggleHUD) }
                    remoteTile("Night / Day", icon: "circle.lefthalf.filled") { sendCmd(.toggleNightMode) }
                }

                if let status = client.lastStatus, let channels = status.favoriteChannels, !channels.isEmpty {
                    HStack {
                        Button { sendCmd(.previousChannel) } label: {
                            Label("Previous channel", systemImage: "chevron.backward").labelStyle(.iconOnly)
                        }
                        Menu {
                            Button("Last watched channel") { sendCmd(.lastChannel) }
                            ForEach(channels) { channel in
                                Button(channel.title) {
                                    client.send(.remoteCommand(CinemaRemoteCommand(kind: .tuneChannel, stringValue: channel.id)))
                                }
                            }
                        } label: {
                            Label("Favorite channels", systemImage: "star")
                                .frame(maxWidth: .infinity)
                        }
                        Button { sendCmd(.nextChannel) } label: {
                            Label("Next channel", systemImage: "chevron.forward").labelStyle(.iconOnly)
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(client.connectedHostName == nil)
                }
                if let error = client.lastStatus?.channelError, client.connectedHostName != nil {
                    Text(error).font(.footnote).foregroundStyle(.secondary)
                }

                if !client.remoteLibrary.isEmpty {
                    Menu {
                        ForEach(client.remoteLibrary) { video in
                            Button(video.title) {
                                client.send(.remoteCommand(CinemaRemoteCommand(kind: .playLibraryItem, stringValue: video.id)))
                            }
                        }
                    } label: {
                        Label("Play from iPad library", systemImage: "film.stack")
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                }

                Text("Touchpad controls the ALTIMA player. Zyryn opens separately on the iPad after you confirm Parked Mode.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding()
            }
            .background(bg)
            .navigationTitle("Cinema Remote")
            .onAppear { sendCmd(.requestLibrary) }
        }
    }

    private var castTab: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let destination = client.incomingDestination, let url = destination.googleDirectionsURL(startNavigation: true) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Destination from iPad").font(.caption).foregroundStyle(.secondary)
                            Text(destination.name).font(.title3.weight(.semibold))
                            Link(destination: url) {
                                Label("Open in Google Maps", systemImage: "arrow.turn.up.right")
                                    .frame(minHeight: 44)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(card, in: RoundedRectangle(cornerRadius: 16))
                    }

                    // Cast URL to Watch Queue
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Send a video or web link").font(.headline)
                        TextField("Title (optional)", text: $castTitle)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(bg))
                        TextField("https://...", text: $castURL)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(bg))
                        HStack {
                            Button("Send Now") { sendCast(enqueue: false) }
                                .frame(maxWidth: .infinity).padding(12)
                                .background(RoundedRectangle(cornerRadius: 10).fill(accent))
                                .foregroundStyle(.white).bold()
                            Button("Add to Queue") { sendCast(enqueue: true) }
                                .frame(maxWidth: .infinity).padding(12)
                                .background(RoundedRectangle(cornerRadius: 10).fill(bg))
                                .foregroundStyle(.white).bold()
                        }
                        Text("Direct HTTPS video links use the ALTIMA player in Parked Mode.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(card))

                    // Send Destination to iPad Navigation
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Send Destination → ALTIMA OS").font(.headline)
                        HStack {
                            TextField("Search place...", text: $placeQuery)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(bg))
                            Button("Search") { searchPlaces() }
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(accent))
                                .foregroundStyle(.white).bold()
                        }
                        ForEach(Array(placeResults.enumerated()), id: \.offset) { _, item in
                            HStack(spacing: 8) {
                                Button {
                                    client.send(.destination(DestinationPayload(
                                        name: item.name ?? "Destination",
                                        address: item.placemark.title ?? "",
                                        latitude: item.placemark.coordinate.latitude,
                                        longitude: item.placemark.coordinate.longitude
                                    )))
                                } label: {
                                    HStack {
                                        Image(systemName: "mappin.circle.fill").foregroundStyle(accent)
                                        VStack(alignment: .leading) {
                                            Text(item.name ?? "Place").font(.subheadline.bold()).foregroundStyle(.white)
                                            Text(item.placemark.title ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                        Spacer()
                                        Text("Send").font(.caption.bold()).foregroundStyle(accent)
                                    }
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(bg))
                                }
                                if let url = googleDirectionsURL(for: item) {
                                    Link(destination: url) {
                                        Image(systemName: "arrow.turn.up.right")
                                            .frame(width: 44, height: 44)
                                    }
                                    .accessibilityLabel("Directions in Google Maps on iPhone")
                                }
                            }
                        }
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(card))
                }
                .padding()
            }
            .background(bg)
            .navigationTitle("Cast & Send")
        }
    }

    private var diagnosticsTab: some View {
        NavigationStack {
            List(client.logs, id: \.self) { line in
                Text(line).font(.system(size: 11, design: .monospaced))
            }
            .navigationTitle("Link Logs")
            .toolbar {
                Button("Copy") {
                    UIPasteboard.general.string = client.logs.joined(separator: "\n")
                }
            }
        }
    }

    private func mediaTime(_ time: Double) -> String {
        guard time.isFinite, time >= 0 else { return "0:00" }
        let value = Int(time)
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    private func googleDirectionsURL(for item: MKMapItem) -> URL? {
        let coordinate = item.placemark.coordinate
        return DestinationPayload(name: item.name ?? "Destination", address: item.placemark.title ?? "",
                                  latitude: coordinate.latitude, longitude: coordinate.longitude).googleDirectionsURL
    }

    private func remoteCircle(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(Circle().fill(card))
        }
    }

    private func remoteTile(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon).foregroundStyle(accent)
                Text(title).font(.subheadline.bold()).foregroundStyle(.white)
                Spacer()
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 12).fill(card))
        }
    }

    private func sendCmd(_ kind: CinemaRemoteCommandKind, num: Double? = nil) {
        client.send(.remoteCommand(CinemaRemoteCommand(kind: kind, numericValue: num)))
    }

    private func sendCast(enqueue: Bool) {
        let trimmed = castURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let lower = trimmed.lowercased()
        let platform = lower.contains("youtu") ? "YouTube" : (lower.contains("6789322932") ? "Zyryn" : "Web")
        let title = castTitle.isEmpty ? platform : castTitle
        client.send(.castURL(CastURLPayload(urlString: trimmed, title: title, platform: platform, enqueue: enqueue)))
        castURL = ""
        castTitle = ""
    }

    private func searchPlaces() {
        let q = placeQuery.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = q
        MKLocalSearch(request: req).start { resp, _ in
            Task { @MainActor in
                placeResults = resp?.mapItems ?? []
            }
        }
    }
}
