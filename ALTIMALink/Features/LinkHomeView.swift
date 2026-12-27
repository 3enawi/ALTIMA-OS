import MapKit
import SwiftUI
import UIKit

public struct LinkHomeView: View {
    @StateObject private var client = AltimaLinkClient()
    @StateObject private var gps = PhoneGPSBroadcaster()

    @State private var manualIP = ""
    @State private var castURL = ""
    @State private var castTitle = ""
    @State private var placeQuery = ""
    @State private var placeResults: [MKMapItem] = []

    private let bg = Color(red: 11 / 255, green: 13 / 255, blue: 16 / 255)
    private let card = Color(red: 21 / 255, green: 24 / 255, blue: 30 / 255)
    private let accent = Color(red: 224 / 255, green: 58 / 255, blue: 62 / 255)

    public var body: some View {
        TabView {
            connectTab
                .tabItem { Label("Connect", systemImage: "iphone.radiowaves.left.and.right") }
            remoteTab
                .tabItem { Label("Remote", systemImage: "appletvremote.gen4.fill") }
            castTab
                .tabItem { Label("Cast & Send", systemImage: "square.and.arrow.up.fill") }
            diagnosticsTab
                .tabItem { Label("Logs", systemImage: "waveform.path.ecg") }
        }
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
        .onChange(of: client.connectedHostName) { _, newHost in
            if newHost != nil && !gps.isSimulatingDrive && !gps.isBroadcasting && gps.authorizationStatus != .denied && gps.authorizationStatus != .restricted {
                gps.start()
            }
        }
    }

    private var connectTab: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Status Header
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Circle()
                                .fill(client.connectedHostName != nil ? Color.green : Color.orange)
                                .frame(width: 10, height: 10)
                            Text(client.connectedHostName ?? "Not Connected")
                                .font(.headline)
                            Spacer()
                            if client.connectedHostName != nil {
                                Button("Disconnect") { client.disconnect() }
                                    .font(.caption.bold())
                                    .foregroundStyle(.orange)
                            }
                        }
                        Text("Transport: \(client.activeTransportLabel) · State: \(client.stateMachine.currentState.rawValue)")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(card))

                    // GPS Bridge Toggle
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: "location.fill").foregroundStyle(accent)
                            Text("Live GPS Bridge → iPad").font(.headline)
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { gps.isBroadcasting },
                                set: { _ in gps.toggle() }
                            ))
                            .labelsHidden()
                        }
                        HStack {
                            Text(String(format: "%.1f km/h · %.0f°", gps.lastSpeedKMH, gps.lastHeadingDegrees)).font(.title3.bold().monospacedDigit())
                            Spacer()
                            Text(String(format: "±%.0f m · %d fixes", gps.lastAccuracyMeters, gps.sentFixCount))
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(card))

                    // Simulated Drive (Test Only)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: "steeringwheel").foregroundStyle(.orange)
                            Text("Simulated Drive (Test Only)").font(.headline)
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { gps.isSimulatingDrive },
                                set: { _ in gps.toggleSimulatedDrive() }
                            ))
                            .tint(.orange)
                            .labelsHidden()
                        }
                        Text("SIMULATION — NOT REAL GPS · Streams a live Sharjah road loop over the real connection to test map motion & 3D chase camera.")
                            .font(.caption)
                            .foregroundStyle(gps.isSimulatingDrive ? .orange : .secondary)
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(card))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(gps.isSimulatingDrive ? Color.orange.opacity(0.8) : Color.clear, lineWidth: 1)
                    )

                    // Discovered iPads
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Discovered ALTIMA OS").font(.headline)
                            Spacer()
                            Button("Rescan") { client.startDiscovery() }.font(.caption.bold())
                        }
                        if client.discoveredHeadUnits.isEmpty {
                            Text("Open ALTIMA OS on your iPad on the same Wi-Fi or Hotspot.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(client.discoveredHeadUnits) { unit in
                            Button {
                                client.connect(to: unit)
                            } label: {
                                HStack {
                                    Image(systemName: "ipad.landscape").foregroundStyle(accent)
                                    Text(unit.name).font(.subheadline.bold()).foregroundStyle(.white)
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                                }
                                .padding()
                                .background(RoundedRectangle(cornerRadius: 12).fill(bg))
                            }
                        }
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(card))

                    // Manual IP Fallback
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Manual IP Connect").font(.headline)
                        HStack {
                            TextField("e.g. 172.20.10.2", text: $manualIP)
                                .keyboardType(.decimalPad)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(bg))
                            Button("Connect") { client.connectManually(host: manualIP) }
                                .font(.subheadline.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(accent))
                        }
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(card))
                }
                .padding()
            }
            .background(bg)
            .navigationTitle("ALTIMA Link")
        }
    }

    private var remoteTab: some View {
        NavigationStack {
            ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 4) {
                    Text(client.lastStatus?.title ?? "Ready for Cinema Remote")
                        .font(.headline)
                        .lineLimit(1)
                    Text(client.lastStatus?.subtitle ?? "Connect to ALTIMA OS on iPad")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 16).fill(card))

                if let status = client.lastStatus, status.duration.isFinite, status.duration > 0 {
                    ProgressView(value: min(max(status.currentTime, 0), status.duration), total: status.duration)
                        .accessibilityLabel("Playback progress")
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

                Text("Confirm Parked Mode on the iPad before opening a video or Zyryn.")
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

    private func googleDirectionsURL(for item: MKMapItem) -> URL? {
        var components = URLComponents(string: "https://www.google.com/maps/dir/")
        let coordinate = item.placemark.coordinate
        components?.queryItems = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "destination", value: "\(coordinate.latitude),\(coordinate.longitude)"),
            URLQueryItem(name: "travelmode", value: "driving")
        ]
        return components?.url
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
