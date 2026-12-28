import Combine
import CoreLocation
import Foundation
import SwiftUI

@MainActor
public final class AppEnvironment: ObservableObject {
    public let logger: DiagnosticLogger
    public let health: DeviceHealthMonitor
    public let network: NetworkDiagnosticsService
    public let bluetooth: BluetoothDiagnosticsService
    public let linkServer: AltimaLinkServer
    public let wifiDrop: WiFiDropServer
    public let location: LocationAndMotionEngine
    public let weather: WeatherService
    public let audio: AudioEngineService
    public let library: CinemaLibraryStore
    public let downloads: CinemaDownloadManager
    public let voice: VoiceCommandService
    public let carPlayResearch: DirectCarPlayResearchEngine
    public let inAppBrowser: InAppBrowserController

    // User-persisted UI preferences
    @Published public var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "altima.lang") }
    }
    @Published public var appearanceMode: AltimaAppearanceMode {
        didSet { UserDefaults.standard.set(appearanceMode.rawValue, forKey: "altima.appearance") }
    }
    @Published public var accentPreset: AltimaAccentPreset {
        didSet { UserDefaults.standard.set(accentPreset.rawValue, forKey: "altima.accent") }
    }
    @Published public var dimLevel: Double {
        didSet { UserDefaults.standard.set(dimLevel, forKey: "altima.dimLevel") }
    }
    @Published public var parkedConfirmed: Bool = false
    @Published public var activeVideoItem: LocalMediaItem? {
        didSet { if oldValue?.id != activeVideoItem?.id { cinemaStatus = nil } }
    }
    @Published public var selectedDestination: FavoriteDestination?
    @Published public private(set) var parkingSpot: DestinationPayload? =
        UserDefaults.standard.data(forKey: "altima.parking.spot").flatMap { try? JSONDecoder().decode(DestinationPayload.self, from: $0) }

    @discardableResult
    public func saveParkingSpot() -> Bool {
        guard let coordinate = location.parkingCoordinate() else { return false }
        let spot = DestinationPayload(name: "Parking", address: "", latitude: coordinate.latitude,
                                      longitude: coordinate.longitude, source: DestinationPayload.parkingSource)
        guard let encoded = try? JSONEncoder().encode(spot) else { return false }
        parkingSpot = spot
        UserDefaults.standard.set(encoded, forKey: "altima.parking.spot")
        return true
    }

    public func clearParkingSpot() {
        parkingSpot = nil
        UserDefaults.standard.removeObject(forKey: "altima.parking.spot")
    }
    @Published public var showFullScreenHUD: Bool = false
    @Published public var activeSection: AppSection = .home
    @Published public var preferredCinemaTab: Int = 2
    @Published public var catalogCredentialsVersion: Int = 0
    let cinemaAddons = CinemaAddonStore()
    let cinemaWatch = CinemaWatchStore()

    func applyCinemaSetup(_ bundle: CinemaSetupBundle) -> (savedTMDB: Bool, savedOMDb: Bool, addonsToRefresh: [CinemaAddon]) {
        var savedTMDB = false
        var savedOMDb = false
        if let rawToken = bundle.tmdbToken?.trimmingCharacters(in: .whitespacesAndNewlines), !rawToken.isEmpty {
            savedTMDB = KeychainHelper.save(rawToken, account: CatalogAPI.tmdbAccount)
        }
        if let rawKey = bundle.omdbKey?.trimmingCharacters(in: .whitespacesAndNewlines), !rawKey.isEmpty {
            savedOMDb = KeychainHelper.save(rawKey, account: CatalogAPI.omdbAccount)
        }
        if let low = bundle.lowBandwidth {
            UserDefaults.standard.set(low, forKey: "cinema.lowBandwidth")
            UserDefaults.standard.set((low ? CinemaQualityMode.balanced : CinemaQualityMode.high).rawValue, forKey: "cinema.qualityMode")
        }
        let urls = CinemaSetupImporter.sanitizedAddons(from: bundle)
        let added = urls.isEmpty ? [] : (cinemaAddons.addManifestURLs(urls) ?? [])
        let emptyManifests = cinemaAddons.addons.filter { $0.manifest.resources.isEmpty }
        var seen = Set<UUID>()
        let toRefresh = (added + emptyManifests).filter { seen.insert($0.id).inserted }
        if savedTMDB || savedOMDb {
            catalogCredentialsVersion += 1
        }
        logger.info("CinemaSetup", "Applied setup bundle: tmdb=\(savedTMDB), omdb=\(savedOMDb), added=\(added.count), refresh=\(toRefresh.count)")
        return (savedTMDB, savedOMDb, toRefresh)
    }
    @Published private(set) var channelError: String?
    private var channelTuning: Task<Void, Never>?
    private var channelRequest: UUID?

    func tuneChannel(id: String) {
        guard parkedConfirmed, !cinemaMotionDetected,
              let channel = cinemaWatch.favorites.first(where: { $0.id == id }) else { return }
        channelError = nil
        channelTuning?.cancel()
        let request = UUID()
        channelRequest = request
        let addons = cinemaAddons.addons
        let low = UserDefaults.standard.object(forKey: "cinema.lowBandwidth") as? Bool ?? true
        channelTuning = Task { [weak self] in
            let sources = await CinemaSourceResolver.sources(for: channel, addons: addons)
            guard let self, !Task.isCancelled, request == self.channelRequest,
                  self.parkedConfirmed, !self.cinemaMotionDetected else { return }
            guard let selected = CinemaSourceResolver.pick(from: sources, lowBandwidth: low),
                  var item = LocalMediaItem.addonStream(url: selected.url, title: channel.title,
                                                       subtitle: nil, lowBandwidth: low) else {
                channelError = translated("ما لقينا مصدراً مناسباً للقناة.", "No suitable source found for this channel.")
                broadcastPlaybackStatus()
                return
            }
            item.sourceReference = channel
            let referenceRank = selected.stream.lowBandwidthRank ?? .infinity
            item.lighterStreamURL = CinemaSourceResolver.pick(
                from: sources.filter {
                    $0.url != selected.url && ($0.stream.lowBandwidthRank ?? .infinity) < referenceRank
                }, lowBandwidth: true
            )?.url
            playAddonItem(item)
        }
    }

    private func stepChannel(_ step: Int) {
        let channels = cinemaWatch.favorites
        guard !channels.isEmpty else { return }
        let active = activeVideoItem?.sourceReference?.id
        let current = channels.firstIndex { $0.id == active }
        let target = current.map { ($0 + step + channels.count) % channels.count }
            ?? (step < 0 ? channels.count - 1 : 0)
        tuneChannel(id: channels[target].id)
    }

    func playAddonItem(_ item: LocalMediaItem) {
        guard parkedConfirmed, !cinemaMotionDetected else { return }
        channelTuning?.cancel()
        channelRequest = nil
        channelError = nil
        if let channel = item.sourceReference { cinemaWatch.rememberChannel(channel) }
        activeVideoItem = item
    }

    // Remote cinema command channel forwarded to active CinemaPlayerView
    private var onCinemaRemoteCommand: ((CinemaRemoteCommand) -> Void)?
    private var cinemaRemoteOwner: UUID?

    func setCinemaRemote(owner: UUID, handler: @escaping (CinemaRemoteCommand) -> Void) {
        cinemaRemoteOwner = owner
        onCinemaRemoteCommand = handler
    }

    func clearCinemaRemote(owner: UUID) {
        guard cinemaRemoteOwner == owner else { return }
        cinemaRemoteOwner = nil
        onCinemaRemoteCommand = nil
    }
    private var cancellables = Set<AnyCancellable>()
    private var cinemaStatus: PlaybackStatusPayload?

    public var palette: AltimaPalette {
        AltimaPalette.resolve(mode: appearanceMode, accentPreset: accentPreset)
    }

    public var l10n: L10n { L10n(language) }

    public init() {
        let log = DiagnosticLogger()
        self.logger = log
        self.health = DeviceHealthMonitor()
        self.network = NetworkDiagnosticsService(logger: log)
        self.bluetooth = BluetoothDiagnosticsService(logger: log)
        self.linkServer = AltimaLinkServer(logger: log)
        self.wifiDrop = WiFiDropServer(logger: log)
        self.location = LocationAndMotionEngine(logger: log)
        self.weather = WeatherService()
        self.audio = AudioEngineService(logger: log)
        let lib = CinemaLibraryStore(logger: log)
        self.library = lib
        self.downloads = CinemaDownloadManager(library: lib, logger: log)
        self.voice = VoiceCommandService(logger: log)
        self.carPlayResearch = DirectCarPlayResearchEngine(logger: log)
        self.inAppBrowser = InAppBrowserController()

        let savedLang = UserDefaults.standard.string(forKey: "altima.lang")
        self.language = AppLanguage(rawValue: savedLang ?? "ar") ?? .arabic

        let savedMode = UserDefaults.standard.string(forKey: "altima.appearance")
        self.appearanceMode = AltimaAppearanceMode(rawValue: savedMode ?? "Night") ?? .night

        let savedAccent = UserDefaults.standard.string(forKey: "altima.accent")
        self.accentPreset = AltimaAccentPreset(rawValue: savedAccent ?? "Nismo Vermilion") ?? .nismoCrimson

        self.dimLevel = UserDefaults.standard.double(forKey: "altima.dimLevel")

        wireServices()
    }

    private func wireServices() {
        let childPublishers: [ObservableObjectPublisher] = [
            logger.objectWillChange,
            health.objectWillChange,
            network.objectWillChange,
            bluetooth.objectWillChange,
            linkServer.objectWillChange,
            wifiDrop.objectWillChange,
            location.objectWillChange,
            weather.objectWillChange,
            audio.objectWillChange,
            library.objectWillChange,
            voice.objectWillChange,
            carPlayResearch.objectWillChange,
            inAppBrowser.objectWillChange
        ]
        for pub in childPublishers {
            pub.sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
        }

        Publishers.Merge(audio.$currentAudioTime.map { _ in () }, audio.$isPlayingLocalAudio.map { _ in () })
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .throttle(for: .milliseconds(450), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] _ in
                guard let self, self.activeVideoItem == nil, self.linkServer.connectedPeerName != nil else { return }
                self.broadcastPlaybackStatus()
            }
            .store(in: &cancellables)

        network.$primaryIPv4
            .sink { [weak self] ip in
                self?.linkServer.connectToHotspotHostIfNeeded(localIPv4: ip)
            }
            .store(in: &cancellables)

        wifiDrop.onFileUploaded = { [weak self] _ in
            self?.library.rescan()
        }
        linkServer.onTelemetry = { [weak self] payload in
            guard let self else { return }
            self.location.ingestPhoneTelemetry(payload)
            self.weather.updateIfNeeded(for: CLLocationCoordinate2D(latitude: payload.latitude, longitude: payload.longitude))
            if ProcessInfo.processInfo.arguments.contains("--ci-fast-boot") && (self.linkServer.receivedPacketCount <= 2 || self.linkServer.receivedPacketCount % 5 == 0) {
                self.writeCIProbeSnapshot(lastTelemetry: payload)
            }
        }
        linkServer.onHeading = { [weak self] degrees in
            self?.location.ingestPhoneHeading(degrees)
        }
        linkServer.$connectedPeerName
            .sink { [weak self] peer in
                guard let self, peer != nil,
                      ProcessInfo.processInfo.arguments.contains("--ci-fast-boot") else { return }
                self.writeCIProbeSnapshot(lastTelemetry: nil)
            }
            .store(in: &cancellables)
        location.$currentCoordinate
            .sink { [weak self] coord in
                guard let self, let coord, self.location.isSimulatingDrive else { return }
                self.weather.updateIfNeeded(for: coord)
            }
            .store(in: &cancellables)
        linkServer.onDestination = { [weak self] payload in
            guard let self else { return }
            let dest = FavoriteDestination(
                name: payload.name,
                address: payload.address,
                latitude: payload.latitude,
                longitude: payload.longitude
            )
            self.selectedDestination = dest
            self.activeSection = .navigation
        }
        linkServer.onCastURL = { [weak self] payload in
            guard let self else { return }
            let item = WatchQueueItem(
                title: payload.title,
                urlString: payload.urlString,
                platform: payload.platform
            )
            if payload.enqueue {
                self.library.watchQueue.append(item)
            } else {
                self.library.watchQueue.insert(item, at: 0)
                self.preferredCinemaTab = 0
                self.activeSection = .cinema
                self.playCinemaLink(item)

            }
        }
        linkServer.onRemoteCommand = { [weak self] cmd in
            self?.handleRemoteCommand(cmd)
        }
        voice.onAction = { [weak self] action in
            self?.handleVoiceAction(action)
        }
    }

    public func bootServices() {
        logger.info("Boot", "ALTIMA OS v0.5.2 started on \(health.deviceModel), iPadOS \(health.systemVersion)")
        linkServer.start()
        location.startLocationUpdates()
        bluetooth.initializeIfNeeded()
        network.startBrowsing()
        linkServer.connectToHotspotHostIfNeeded(localIPv4: network.primaryIPv4)
        if ProcessInfo.processInfo.arguments.contains("--ci-fast-boot") {
            writeCIProbeSnapshot(lastTelemetry: nil)
        }
    }

    private func writeCIProbeSnapshot(lastTelemetry: TelemetryPayload?) {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let fileURL = docs.appendingPathComponent("ci_probe.json")
        let coord = lastTelemetry.map { ($0.latitude, $0.longitude) }
            ?? location.currentCoordinate.map { ($0.latitude, $0.longitude) }
        let speedKMH = lastTelemetry.map { max(0, $0.speedMPS * 3.6) } ?? location.currentSpeedKMH
        let heading = lastTelemetry.map { $0.courseDegrees } ?? location.headingDegrees
        let payload: [String: Any] = [
            "connectedPeer": linkServer.connectedPeerName ?? "",
            "transport": linkServer.activeTransportLabel,
            "receivedPackets": linkServer.receivedPacketCount,
            "lastSpeedKMH": speedKMH,
            "lastHeading": heading,
            "latitude": coord?.0 ?? 0,
            "longitude": coord?.1 ?? 0,
            "source": location.source.rawValue,
            "state": linkServer.stateMachine.currentState.rawValue,
            "timestamp": ISO8601DateFormatter().string(from: Date())
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    public func handleAppBecameActive() {
        linkServer.ensureRunning()
        network.refreshInterfaces()
        network.startBrowsing()
        linkServer.connectToHotspotHostIfNeeded(localIPv4: network.primaryIPv4)
        audio.refreshRoute()
        health.refresh()
        if let coord = location.currentCoordinate {
            weather.updateIfNeeded(for: coord)
        }
    }

    public func playCinemaLink(_ item: WatchQueueItem) {
        guard parkedConfirmed, !cinemaMotionDetected, let url = URL(string: item.urlString),
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        if let stream = LocalMediaItem.stream(url: url, title: item.title) {
            activeVideoItem = stream
        } else {
            inAppBrowser.load(urlString: url.absoluteString)
        }
    }

    public func openZyryn() {
        guard parkedConfirmed, !cinemaMotionDetected else { return }
        let shortcut = library.shortcuts.first { $0.name.lowercased() == "zyryn" }
        openExternalURL(primary: shortcut?.primaryURL ?? "zyryn://",
                        fallback: shortcut?.fallbackURL ?? "https://apps.apple.com/app/id6789322932")
    }

    public func openInAppYouTube() {
        inAppBrowser.load(urlString: "https://m.youtube.com")
        preferredCinemaTab = 0
        activeSection = .cinema
    }

    public var cinemaMotionDetected: Bool {
        location.source != .unavailable && location.source != .simulatedDrive && location.currentSpeedKMH >= 5
    }

    public func handleRemoteCommand(_ cmd: CinemaRemoteCommand) {
        switch cmd.kind {
        case .tuneChannel:
            if let id = cmd.stringValue { tuneChannel(id: id) }
        case .nextChannel: stepChannel(1)
        case .previousChannel: stepChannel(-1)
        case .lastChannel:
            if let id = cinemaWatch.previousChannelID { tuneChannel(id: id) }
        case .requestLibrary:
            broadcastPlaybackStatus(includeLibrary: true)
            return
        case .playLibraryItem:
            guard parkedConfirmed, !cinemaMotionDetected, let id = cmd.stringValue,
                  let video = library.items.first(where: { $0.id == id && $0.kind == .video }) else { return }
            activeSection = .cinema
            activeVideoItem = video
        case .openZyryn:
            activeSection = .cinema
            preferredCinemaTab = 1
            guard parkedConfirmed, !cinemaMotionDetected else { return }
            openZyryn()
        case .seekAbsolute:
            if activeVideoItem != nil {
                onCinemaRemoteCommand?(cmd)
            } else if let time = cmd.numericValue {
                audio.seekAudio(to: time)
            }
        case .seekDelta:
            if activeVideoItem != nil {
                onCinemaRemoteCommand?(cmd)
            } else if let delta = cmd.numericValue {
                audio.seekAudio(to: audio.currentAudioTime + delta)
            }
        case .volumeDelta:
            if activeVideoItem != nil {
                onCinemaRemoteCommand?(cmd)
            } else if let delta = cmd.numericValue {
                audio.adjustPlaybackVolume(by: delta)
            }
        case .toggleHUD:
            showFullScreenHUD.toggle()
        case .toggleNightMode:
            appearanceMode = (appearanceMode == .night) ? .day : .night
        case .dimDelta:
            let delta = cmd.numericValue ?? 0.1
            dimLevel = min(max(dimLevel + delta, 0), 0.72)
        case .openSection:
            if let raw = cmd.stringValue, let target = AppSection(rawValue: raw) {
                activeSection = target
            }
        case .playPause:
            if activeVideoItem != nil {
                onCinemaRemoteCommand?(cmd)
            } else {
                audio.togglePlayPause()
            }
        default:
            onCinemaRemoteCommand?(cmd)
        }
        if activeVideoItem == nil { broadcastPlaybackStatus() }
    }

    private func handleVoiceAction(_ action: VoiceAction) {
        switch action {
        case .home: activeSection = .home
        case .navigation: activeSection = .navigation
        case .performance: activeSection = .performance
        case .hud:
            activeSection = .performance
            showFullScreenHUD = true
        case .cinema: activeSection = .cinema
        case .music: activeSection = .music
        case .nightMode: appearanceMode = .night
        case .playPause:
            handleRemoteCommand(CinemaRemoteCommand(kind: .playPause))
        case .diagnostics: activeSection = .diagnostics
        }
    }

    public func broadcastPlaybackStatus(
        title: String? = nil,
        subtitle: String? = nil,
        isPlaying: Bool? = nil,
        currentTime: Double? = nil,
        duration: Double? = nil,
        subtitleEnabled: Bool? = nil,
        subtitleOffset: Double? = nil,
        touchLocked: Bool? = nil,
        playerVolume: Double? = nil,
        videoRate: Double? = nil,
        videoFillsScreen: Bool? = nil,
        includeLibrary: Bool = false
    ) {
        let lastVideo = activeVideoItem == nil ? nil : cinemaStatus
        let status = PlaybackStatusPayload(
            title: title ?? lastVideo?.title ?? activeVideoItem?.displayTitle ?? audio.currentAudioTitle,
            subtitle: subtitle ?? lastVideo?.subtitle ?? (activeVideoItem != nil ? "Cinema Player" : audio.currentRouteDescription),
            isPlaying: isPlaying ?? lastVideo?.isPlaying ?? (activeVideoItem == nil && audio.isPlayingLocalAudio),
            currentTime: currentTime ?? lastVideo?.currentTime ?? (activeVideoItem == nil ? audio.currentAudioTime : 0),
            duration: duration ?? lastVideo?.duration ?? (activeVideoItem == nil ? audio.currentAudioDuration : 0),
            subtitleEnabled: subtitleEnabled ?? lastVideo?.subtitleEnabled ?? true,
            subtitleOffset: subtitleOffset ?? lastVideo?.subtitleOffset ?? 0,
            dimLevel: dimLevel,
            touchLocked: touchLocked ?? lastVideo?.touchLocked ?? false,
            activeSection: activeSection.rawValue,
            volume: playerVolume ?? lastVideo?.volume ?? (activeVideoItem == nil ? audio.playbackVolume : nil),
            videoRate: videoRate ?? lastVideo?.videoRate,
            videoFillsScreen: videoFillsScreen ?? lastVideo?.videoFillsScreen,
            favoriteChannels: parkedConfirmed && !cinemaMotionDetected ? cinemaWatch.favorites.map {
                RemoteMediaItem(id: $0.id, title: $0.title)
            } : [],
            channelError: channelError,
            library: includeLibrary ? library.items.filter { parkedConfirmed && !cinemaMotionDetected && $0.kind == .video }.prefix(100).map {
                RemoteMediaItem(id: $0.id, title: $0.displayTitle)
            } : nil
        )
        if activeVideoItem != nil { cinemaStatus = status } else { cinemaStatus = nil }
        linkServer.send(.playbackStatus(status))
    }

    public func openExternalURL(primary: String, fallback: String) {
        guard let primaryURL = URL(string: primary) else { return }
        UIApplication.shared.open(primaryURL, options: [:]) { success in
            if !success, let fallbackURL = URL(string: fallback), fallbackURL != primaryURL {
                UIApplication.shared.open(fallbackURL)
            }
        }
    }

    public func runCapabilityProbe() {
        network.runListenerProbe()
        network.startBrowsing()
        bluetooth.startBLEScan()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let self else { return }
            let netPass = self.network.localListenerProbeStatus.hasPrefix("PASS")
            let bonjourReady = self.linkServer.isRunning || self.network.bonjourStatus.hasPrefix("Ready")
            self.carPlayResearch.updateProbeResults(
                networkPass: netPass,
                bonjourReady: bonjourReady,
                btPoweredOn: self.bluetooth.isPoweredOn
            )
        }
    }

    public func resetAllData() {
        channelTuning?.cancel()
        channelRequest = nil
        channelError = nil
        cinemaAddons.clear()
        cinemaWatch.clear()
        KeychainHelper.save("", account: CatalogAPI.tmdbAccount)
        KeychainHelper.save("", account: CatalogAPI.omdbAccount)
        clearParkingSpot()
        library.resetAllLocalData()
        dimLevel = 0
        appearanceMode = .night
        accentPreset = .nismoCrimson
        parkedConfirmed = false
        logger.clear()
    }
}
