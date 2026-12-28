import Foundation
import Security

public enum MediaKind: String, Codable {
    case video
    case audio
}

public struct LocalMediaItem: Identifiable, Equatable, Codable {
    public let id: String // filename
    public let filename: String
    public let displayTitle: String
    public let seriesName: String
    public let isSeries: Bool
    public let season: Int?
    public let episode: Int?
    public let kind: MediaKind
    public let fileSizeBytes: Int64
    public var subtitleFilename: String?
    public var resumePositionSeconds: Double
    public var streamURL: URL?
    public var remoteSubtitleURL: URL?
    public var lowBandwidth: Bool?
    public var requestHeaders: [String: String]? = nil
    public var qualityMode: String? = nil
    public var availableSubtitles: [CinemaSubtitleOption]? = nil
    public var autoSubtitlesDisabled: Bool? = nil
    var compatibilityDecoder: Bool?
    var sourceReference: CinemaSourceReference?
    var lighterStreamURL: URL?

    static func addonStream(url: URL, title: String, subtitle: URL?, lowBandwidth: Bool,
                            compatibilityDecoder: Bool = false,
                            requestHeaders: [String: String]? = nil,
                            qualityMode: CinemaQualityMode? = nil,
                            availableSubtitles: [CinemaSubtitleOption]? = nil,
                            autoSubtitlesDisabled: Bool = false) -> LocalMediaItem? {
        guard let url = AddonAPI.webURL(url.absoluteString, secure: false) else { return nil }
        let cleanedHeaders = (requestHeaders?.isEmpty == false) ? requestHeaders : nil
        let resolvedQuality = qualityMode ?? (lowBandwidth ? .saver : .balanced)
        return LocalMediaItem(id: UUID().uuidString, filename: "", displayTitle: title,
                              seriesName: "", isSeries: false, season: nil, episode: nil,
                              kind: .video, fileSizeBytes: 0, subtitleFilename: nil,
                              resumePositionSeconds: 0, streamURL: url,
                              remoteSubtitleURL: subtitle,
                              lowBandwidth: resolvedQuality == .saver,
                              requestHeaders: cleanedHeaders,
                              qualityMode: resolvedQuality.rawValue,
                              availableSubtitles: (availableSubtitles?.isEmpty == false) ? availableSubtitles : nil,
                              autoSubtitlesDisabled: autoSubtitlesDisabled,
                              compatibilityDecoder: compatibilityDecoder)
    }

    public static func stream(url: URL, title: String) -> LocalMediaItem? {
        guard url.scheme?.lowercased() == "https", url.host != nil,
              ["m3u8", "mp4", "m4v", "mov"].contains(url.pathExtension.lowercased()) else { return nil }
        return LocalMediaItem(id: UUID().uuidString, filename: "", displayTitle: title,
                              seriesName: "", isSeries: false, season: nil, episode: nil,
                              kind: .video, fileSizeBytes: 0, subtitleFilename: nil,
                              resumePositionSeconds: 0, streamURL: url)
    }

    public var url: URL {
        streamURL ?? CinemaLibraryStore.libraryDirectory.appendingPathComponent(filename)
    }

    public var subtitleURL: URL? {
        guard let subtitleFilename else { return nil }
        return CinemaLibraryStore.libraryDirectory.appendingPathComponent(subtitleFilename)
    }
}

public struct EntertainmentShortcut: Identifiable, Codable, Equatable {
    public var id: UUID
    public var name: String
    public var category: String // "cinema", "navigation", "music", "web"
    public var primaryURL: String
    public var fallbackURL: String
    public var iconName: String
    public var badge: String?

    public init(
        id: UUID = UUID(),
        name: String,
        category: String,
        primaryURL: String,
        fallbackURL: String,
        iconName: String,
        badge: String? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.primaryURL = primaryURL
        self.fallbackURL = fallbackURL
        self.iconName = iconName
        self.badge = badge
    }
}

public struct WatchQueueItem: Identifiable, Codable, Equatable {
    public var id: UUID
    public var title: String
    public var urlString: String
    public var platform: String
    public var addedAt: Date

    public init(id: UUID = UUID(), title: String, urlString: String, platform: String = "web", addedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.platform = platform
        self.addedAt = addedAt
    }
}

public struct FavoriteDestination: Identifiable, Codable, Equatable {
    public var id: UUID
    public var name: String
    public var address: String
    public var latitude: Double
    public var longitude: Double
    public var iconName: String

    public init(
        id: UUID = UUID(),
        name: String,
        address: String,
        latitude: Double,
        longitude: Double,
        iconName: String = "mappin.circle.fill"
    ) {
        self.id = id
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.iconName = iconName
    }
}

public enum KeychainHelper {
    @discardableResult
    public static func save(_ value: String, account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.altimaos.infotainment",
            kSecAttrAccount as String: account
        ]
        if value.isEmpty {
            let status = SecItemDelete(query as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }

        let data = Data(value.utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }

        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    public static func read(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.altimaos.infotainment",
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }
}

@MainActor
public final class CinemaLibraryStore: ObservableObject {
    @Published public private(set) var items: [LocalMediaItem] = []
    @Published public var shortcuts: [EntertainmentShortcut] = [] {
        didSet { saveJSON(shortcuts, key: Keys.shortcuts) }
    }
    @Published public var watchQueue: [WatchQueueItem] = [] {
        didSet { saveJSON(watchQueue, key: Keys.queue) }
    }
    @Published public var favorites: [FavoriteDestination] = [] {
        didSet { saveJSON(favorites, key: Keys.favorites) }
    }

    public var lastWatchedFilename: String? { UserDefaults.standard.string(forKey: "altima.cinema.lastWatched") }
    private var resumePositions: [String: Double] = [:]
    #if canImport(VLCKit)
    private let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "mkv", "avi", "webm", "ts"]
    #else
    private let videoExtensions: Set<String> = ["mp4", "mov", "m4v"]
    #endif
    private let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "flac"]
    private let subtitleExtensions: Set<String> = ["srt", "vtt"]
    private let logger: DiagnosticLogger

    private enum Keys {
        static let shortcuts = "altima.shortcuts.v1"
        static let queue = "altima.watchqueue.v1"
        static let favorites = "altima.favorites.v1"
        static let resumes = "altima.resumes.v1"
    }

    public nonisolated static var libraryDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("CinemaLibrary", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public init(logger: DiagnosticLogger) {
        self.logger = logger
        resumePositions = loadJSON([String: Double].self, key: Keys.resumes) ?? [:]
        shortcuts = loadJSON([EntertainmentShortcut].self, key: Keys.shortcuts) ?? Self.defaultShortcuts
        watchQueue = loadJSON([WatchQueueItem].self, key: Keys.queue) ?? []
        favorites = loadJSON([FavoriteDestination].self, key: Keys.favorites) ?? []
        ensurePinnedApps()
        rescan()
    }

    /// Guarantees Zyryn (and YouTube) are always pinned at the top of Cinema shortcuts.
    public func ensurePinnedApps() {
        var updated = shortcuts
        if let zyrynIdx = updated.firstIndex(where: { $0.name.lowercased() == "zyryn" }) {
            var zyryn = updated.remove(at: zyrynIdx)
            zyryn.badge = "PINNED"
            if zyryn.primaryURL.isEmpty { zyryn.primaryURL = "zyryn://" }
            if zyryn.fallbackURL.isEmpty { zyryn.fallbackURL = "https://apps.apple.com/app/id6789322932" }
            updated.insert(zyryn, at: 0)
        } else {
            updated.insert(
                EntertainmentShortcut(
                    name: "Zyryn",
                    category: "cinema",
                    primaryURL: "zyryn://",
                    fallbackURL: "https://apps.apple.com/app/id6789322932",
                    iconName: "play.tv.fill",
                    badge: "PINNED"
                ),
                at: 0
            )
        }

        if let ytIdx = updated.firstIndex(where: { $0.name.lowercased() == "youtube" }) {
            if ytIdx != 1 {
                let yt = updated.remove(at: ytIdx)
                updated.insert(yt, at: min(1, updated.count))
            }
        } else {
            updated.insert(
                EntertainmentShortcut(
                    name: "YouTube",
                    category: "cinema",
                    primaryURL: "youtube://",
                    fallbackURL: "https://m.youtube.com",
                    iconName: "play.rectangle.fill",
                    badge: "Video"
                ),
                at: min(1, updated.count)
            )
        }

        if updated != shortcuts {
            shortcuts = updated
        }
    }

    public func deleteShortcut(_ shortcut: EntertainmentShortcut) {
        // Zyryn is pinned and cannot be accidentally deleted
        guard shortcut.name.lowercased() != "zyryn" else { return }
        shortcuts.removeAll { $0.id == shortcut.id }
    }

    public static var defaultShortcuts: [EntertainmentShortcut] {
        [
            EntertainmentShortcut(
                name: "Zyryn",
                category: "cinema",
                primaryURL: "zyryn://",
                fallbackURL: "https://apps.apple.com/app/id6789322932",
                iconName: "play.tv.fill",
                badge: "PINNED"
            ),
            EntertainmentShortcut(
                name: "YouTube",
                category: "cinema",
                primaryURL: "youtube://",
                fallbackURL: "https://m.youtube.com",
                iconName: "play.rectangle.fill",
                badge: "Video"
            ),
            EntertainmentShortcut(
                name: "Netflix",
                category: "cinema",
                primaryURL: "nflx://",
                fallbackURL: "https://www.netflix.com",
                iconName: "film.fill",
                badge: "DRM App"
            ),
            EntertainmentShortcut(
                name: "Shahid",
                category: "cinema",
                primaryURL: "shahid://",
                fallbackURL: "https://shahid.mbc.net",
                iconName: "sparkles.tv.fill",
                badge: "Series"
            ),
            EntertainmentShortcut(
                name: "Apple TV+",
                category: "cinema",
                primaryURL: "https://tv.apple.com",
                fallbackURL: "https://tv.apple.com",
                iconName: "tv.fill"
            ),
            EntertainmentShortcut(
                name: "Disney+",
                category: "cinema",
                primaryURL: "disneyplus://",
                fallbackURL: "https://www.disneyplus.com",
                iconName: "star.circle.fill"
            ),
            EntertainmentShortcut(
                name: "Safari",
                category: "web",
                primaryURL: "https://www.google.com",
                fallbackURL: "https://www.google.com",
                iconName: "safari.fill"
            ),
            EntertainmentShortcut(
                name: "Apple Music",
                category: "music",
                primaryURL: "music://",
                fallbackURL: "https://music.apple.com",
                iconName: "music.note"
            ),
            EntertainmentShortcut(
                name: "Spotify",
                category: "music",
                primaryURL: "spotify://",
                fallbackURL: "https://open.spotify.com",
                iconName: "waveform"
            )
        ]
    }

    public func rescan() {
        let dir = Self.libraryDirectory
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            items = []
            return
        }

        let subtitleFiles = urls
            .filter { subtitleExtensions.contains($0.pathExtension.lowercased()) }
            .map { $0.lastPathComponent }

        var loaded: [LocalMediaItem] = []
        for url in urls {
            let ext = url.pathExtension.lowercased()
            let kind: MediaKind
            if videoExtensions.contains(ext) {
                kind = .video
            } else if audioExtensions.contains(ext) {
                kind = .audio
            } else {
                continue
            }
            let filename = url.lastPathComponent
            let base = (filename as NSString).deletingPathExtension.lowercased()
            let matchedSub = subtitleFiles.first {
                ($0 as NSString).deletingPathExtension.lowercased() == base
            }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
            let info = EpisodeGrouper.parse(filename: filename)
            loaded.append(
                LocalMediaItem(
                    id: filename,
                    filename: filename,
                    displayTitle: info.displayTitle,
                    seriesName: info.seriesName,
                    isSeries: info.isSeries,
                    season: info.season,
                    episode: info.episode,
                    kind: kind,
                    fileSizeBytes: size,
                    subtitleFilename: matchedSub,
                    resumePositionSeconds: resumePositions[filename] ?? 0
                )
            )
        }

        items = loaded.sorted {
            if $0.isSeries != $1.isSeries { return $0.isSeries && !$1.isSeries }
            if $0.seriesName != $1.seriesName { return $0.seriesName < $1.seriesName }
            if ($0.season ?? 0) != ($1.season ?? 0) { return ($0.season ?? 0) < ($1.season ?? 0) }
            if ($0.episode ?? 0) != ($1.episode ?? 0) { return ($0.episode ?? 0) < ($1.episode ?? 0) }
            return $0.filename < $1.filename
        }
    }

    public func importFile(from sourceURL: URL) {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }
        let manager = FileManager.default
        let root = Self.libraryDirectory
        let original = root.appendingPathComponent(sourceURL.lastPathComponent)
        guard sourceURL.standardizedFileURL != original.standardizedFileURL else { rescan(); return }
        var dest = original
        var counter = 2
        while manager.fileExists(atPath: dest.path) {
            let stem = original.deletingPathExtension().lastPathComponent
            dest = root.appendingPathComponent("\(stem) (\(counter))").appendingPathExtension(original.pathExtension)
            counter += 1
        }
        let temporary = root.appendingPathComponent(".import-" + UUID().uuidString)
        defer { try? manager.removeItem(at: temporary) }
        do {
            try manager.copyItem(at: sourceURL, to: temporary)
            try manager.moveItem(at: temporary, to: dest)
            rescan()
            logger.info("CinemaLibrary", "Imported \(sourceURL.lastPathComponent)")
        } catch {
            logger.error("CinemaLibrary", "Import failed: \(error.localizedDescription)")
        }
    }

    public func deleteItem(_ item: LocalMediaItem) {
        try? FileManager.default.removeItem(at: item.url)
        if let sub = item.subtitleURL {
            try? FileManager.default.removeItem(at: sub)
        }
        resumePositions.removeValue(forKey: item.filename)
        saveJSON(resumePositions, key: Keys.resumes)
        rescan()
    }

    public func saveResumePosition(for filename: String, seconds: Double) {
        guard !filename.isEmpty, seconds.isFinite, items.contains(where: { $0.filename == filename }) else { return }
        UserDefaults.standard.set(filename, forKey: "altima.cinema.lastWatched")
        resumePositions[filename] = max(0, seconds)
        saveJSON(resumePositions, key: Keys.resumes)
        if let idx = items.firstIndex(where: { $0.filename == filename }) {
            items[idx].resumePositionSeconds = max(0, seconds)
        }
    }

    public func nextEpisode(after item: LocalMediaItem) -> LocalMediaItem? {
        guard item.isSeries else { return nil }
        let group = items.filter { $0.kind == .video && $0.isSeries && $0.seriesName == item.seriesName }
        guard let idx = group.firstIndex(where: { $0.filename == item.filename }), idx + 1 < group.count else {
            return nil
        }
        return group[idx + 1]
    }

    public func previousEpisode(before item: LocalMediaItem) -> LocalMediaItem? {
        guard item.isSeries else { return nil }
        let group = items.filter { $0.kind == .video && $0.isSeries && $0.seriesName == item.seriesName }
        guard let idx = group.firstIndex(where: { $0.filename == item.filename }), idx > 0 else {
            return nil
        }
        return group[idx - 1]
    }

    public func resetShortcutsToDefaults() {
        shortcuts = Self.defaultShortcuts
    }

    public func resetAllLocalData() {
        UserDefaults.standard.removeObject(forKey: Keys.shortcuts)
        UserDefaults.standard.removeObject(forKey: Keys.queue)
        UserDefaults.standard.removeObject(forKey: Keys.favorites)
        UserDefaults.standard.removeObject(forKey: Keys.resumes)
        resumePositions = [:]
        UserDefaults.standard.removeObject(forKey: "altima.cinema.lastWatched")
        shortcuts = Self.defaultShortcuts
        watchQueue = []
        favorites = []
        rescan()
    }

    private func saveJSON<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func loadJSON<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
