import Foundation
import Combine
import CoreGraphics

public enum CinemaQualityMode: String, CaseIterable, Codable, Identifiable {
    case balanced
    case high
    case saver

    public var id: String { rawValue }

    public var avPeakBitRate: Double {
        switch self {
        case .balanced: return 3_200_000
        case .high: return 0
        case .saver: return 1_500_000
        }
    }

    public var avMaxResolution: CGSize {
        switch self {
        case .balanced: return CGSize(width: 1280, height: 720)
        case .high: return .zero
        case .saver: return CGSize(width: 854, height: 480)
        }
    }

    public var vlcNetworkCachingMs: Int {
        switch self {
        case .balanced: return 1800
        case .high: return 1500
        case .saver: return 2500
        }
    }

    public func shortTitle(isArabic: Bool) -> String {
        switch self {
        case .balanced: return isArabic ? "متوازن 720p" : "Balanced 720p"
        case .high: return isArabic ? "أعلى جودة" : "Highest HD"
        case .saver: return isArabic ? "توفير 480p" : "Saver 480p"
        }
    }

    public func description(isArabic: Bool) -> String {
        switch self {
        case .balanced:
            return isArabic
                ? "يعرض مصادر 720p الواضحة أولاً بسقف ~3 ميغابت/ث (مناسب جداً لنت 3 Mbps)."
                : "Prefers clean 720p sources with a ~3 Mbps cap (great for 3 Mbps internet)."
        case .high:
            return isArabic
                ? "يعرض مصادر 1080p و4K بدون أي حد للسرعة أو الدقة."
                : "Prefers 1080p and 4K sources with no bitrate or resolution cap."
        case .saver:
            return isArabic
                ? "يعرض مصادر 480p/360p بسقف 1.5 ميغابت/ث لتقليل التقطيع مع النت الضعيف جداً."
                : "Prefers 480p/360p sources capped at 1.5 Mbps for very weak connections."
        }
    }
}

public struct CinemaSubtitleOption: Identifiable, Hashable, Codable {
    public let id: String
    public let url: URL
    public let label: String
    public let isArabic: Bool

    public init(id: String, url: URL, label: String, isArabic: Bool) {
        self.id = id
        self.url = url
        self.label = label
        self.isArabic = isArabic
    }
}

struct CinemaAddon: Codable, Identifiable {
    let id: UUID
    var manifestURL: URL
    var manifest: AddonManifest
}

struct AddonManifest: Codable {
    let name: String
    let resources: [Resource]
    let types: [String]?
    let idPrefixes: [String]?
    let catalogs: [AddonCatalog]?

    struct Resource: Codable {
        let name: String
        let types: [String]?
        let idPrefixes: [String]?

        init(from decoder: Decoder) throws {
            if let name = try? decoder.singleValueContainer().decode(String.self) {
                self.name = name
                types = nil
                idPrefixes = nil
                return
            }
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            name = try fields.decode(String.self, forKey: .name)
            types = try fields.decodeIfPresent([String].self, forKey: .types)
            idPrefixes = try fields.decodeIfPresent([String].self, forKey: .idPrefixes)
        }
    }

    func supports(_ resource: String, type: String, id: String) -> Bool {
        resources.contains { item in
            guard item.name == resource else { return false }
            let supportedTypes = item.types ?? types ?? []
            let prefixes = item.idPrefixes ?? idPrefixes ?? []
            return (supportedTypes.isEmpty || supportedTypes.contains(type))
                && (prefixes.isEmpty || prefixes.contains { id.hasPrefix($0) })
        }
    }
}

struct AddonCatalog: Codable, Hashable {
    struct Extra: Codable, Hashable {
        let name: String
        let isRequired: Bool?
    }

    let type: String
    let id: String
    let name: String?
    let extra: [Extra]?

    init(type: String, id: String, name: String?, extra: [Extra]? = nil) {
        self.type = type
        self.id = id
        self.name = name
        self.extra = extra
    }

    var isLive: Bool {
        let type = type.lowercased()
        if ["tv", "tv_channel", "channel", "channels", "iptv", "live", "livetv", "live_tv"].contains(type) {
            return true
        }
        let label = (name ?? "").lowercased()
        return label.contains("live tv") || label.contains("live channels")
            || label.contains("بث مباشر") || label.contains("قنوات مباشرة")
    }

    var requiresSearchOnly: Bool {
        if extra?.contains(where: { $0.name.lowercased() == "search" && $0.isRequired == true }) == true {
            return true
        }
        if id.lowercased().contains("_search_") {
            return true
        }
        return (name ?? "").contains("🔎")
    }

    var isNonArabicOrEnglishOrJunk: Bool {
        let combined = "\(id) \(name ?? "")".lowercased()
        let alwaysJunk = ["xxx", "18+", "adult", "premium_promo", "sonix addons • premium", "tr bein"]
        if alwaysJunk.contains(where: { combined.contains($0) }) {
            return true
        }
        let keepArabicOrEnglish = [
            "arab", "عرب", "english", "united kingdom", "vavoo_tv_uk",
            "usa", "us 24", "bein", "osn", "mbc", "shahid", "syria", "saudi",
            "egypt", "lebanon", "emirates", "tarab", "documentary",
            "soccer", "football", "basketball", "live now", "upcoming", "channels"
        ]
        if keepArabicOrEnglish.contains(where: { combined.contains($0) }) {
            return false
        }
        let foreignTokens = [
            "italia", "italy", "france", "french", "germany", "german", "deutsch",
            "portugal", "portuguese", "spain", "spanish", "español", "espanol", "latino",
            "albania", "turkey", "turkish", "nederland", "dutch", "balkans",
            "russia", "russian", "romania", "poland", "polish", "bulgaria",
            "hindi", "bollywood", "tamil", "telugu", "malayalam",
            "vavoo_tv_it", "vavoo_tv_fr", "vavoo_tv_de", "vavoo_tv_pt",
            "vavoo_tv_es", "vavoo_tv_al", "vavoo_tv_tr", "vavoo_tv_nl",
            "vavoo_tv_bk", "vavoo_tv_ru", "vavoo_tv_ro", "vavoo_tv_pl", "vavoo_tv_bg"
        ]
        return foreignTokens.contains(where: { combined.contains($0) })
    }
}

struct AddonCatalogTitle: Decodable, Identifiable {
    let id: String
    let name: String
    let type: String?
}

struct AddonEpisode: Decodable, Identifiable {
    let id: String
    let title: String?
    let name: String?
    let season: Int?
    let episode: Int?
}

struct AddonSubtitle: Decodable, Identifiable, Hashable {
    let id: String
    let url: String
    let lang: String?
    var secureURL: URL? { AddonAPI.webURL(url, secure: true) }
    var playbackURL: URL? { AddonAPI.webURL(url, secure: false) }

    var isArabic: Bool {
        let normalized = (lang ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return false }
        return ["ar", "ara", "arb"].contains(normalized)
            || normalized.hasPrefix("ar-")
            || normalized.hasPrefix("ar_")
            || normalized.contains("arab")
            || normalized.contains("عرب")
    }

    var isEnglish: Bool {
        let normalized = (lang ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return false }
        return ["en", "eng"].contains(normalized)
            || normalized.hasPrefix("en-")
            || normalized.hasPrefix("en_")
            || normalized.contains("english")
    }

    var displayLanguage: String {
        if isArabic { return "العربية" }
        if isEnglish { return "English" }
        let normalized = (lang ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "tr", "tur", "turkish": return "Türkçe"
        case "fr", "fra", "fre", "french": return "Français"
        case "es", "spa", "spanish": return "Español"
        case "de", "deu", "ger", "german": return "Deutsch"
        case "it", "ita", "italian": return "Italiano"
        case "pt", "por", "portuguese": return "Português"
        case "ru", "rus", "russian": return "Русский"
        case "hi", "hin", "hindi": return "हिन्दी"
        case "fa", "fas", "per", "persian": return "فارسي"
        default:
            let trimmed = (lang ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "—" : trimmed
        }
    }

    private var shortTag: String? {
        let raw = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty,
              !raw.lowercased().hasPrefix("http"),
              !raw.contains("token"),
              !raw.contains("auth"),
              !raw.contains("key="),
              raw.count <= 24 else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._- "))
        guard raw.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        if Int(raw) != nil { return nil }
        if raw.lowercased() == lang?.lowercased() { return nil }
        return raw.replacingOccurrences(of: "_", with: " ")
    }

    static func buildOptions(from subtitles: [AddonSubtitle]) -> [CinemaSubtitleOption] {
        var seen = Set<String>()
        var unique: [(sub: AddonSubtitle, url: URL)] = []
        for sub in subtitles {
            guard sub.isArabic || sub.isEnglish else { continue }
            guard let url = sub.playbackURL else { continue }
            let key = url.absoluteString
            if seen.insert(key).inserted {
                unique.append((sub, url))
            }
        }
        unique.sort { lhs, rhs in
            if lhs.sub.isArabic != rhs.sub.isArabic { return lhs.sub.isArabic }
            if lhs.sub.isEnglish != rhs.sub.isEnglish { return lhs.sub.isEnglish }
            if lhs.sub.displayLanguage != rhs.sub.displayLanguage {
                return lhs.sub.displayLanguage.localizedCaseInsensitiveCompare(rhs.sub.displayLanguage) == .orderedAscending
            }
            return lhs.sub.id < rhs.sub.id
        }

        var countsByLanguage: [String: Int] = [:]
        var options: [CinemaSubtitleOption] = []
        for entry in unique {
            let langName = entry.sub.displayLanguage
            let currentCount = countsByLanguage[langName, default: 0]
            guard currentCount < 15, options.count < 40 else { continue }
            let nextIndex = currentCount + 1
            countsByLanguage[langName] = nextIndex
            let base = "\(langName) #\(nextIndex)"
            let label: String
            if let hint = entry.sub.shortTag {
                label = "\(base) · \(hint)"
            } else {
                label = base
            }
            options.append(CinemaSubtitleOption(
                id: entry.url.absoluteString,
                url: entry.url,
                label: label,
                isArabic: entry.sub.isArabic
            ))
        }
        return options
    }
}

struct AddonStream: Decodable {
    let name: String?
    let title: String?
    let description: String?
    let url: String?
    let externalUrl: String?
    let infoHash: String?
    let subtitles: [AddonSubtitle]?
    let behaviorHints: Hints?

    struct Hints: Decodable {
        let notWebReady: Bool?
        let proxyHeaders: Headers?
        struct Headers: Decodable {
            let request: [String: String]?
            let response: [String: String]?
        }
    }

    var label: String {
        [name, description ?? title].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var resolution: Int? {
        let text = label.lowercased()
        if text.contains("4k") || text.contains("uhd") { return 2160 }
        return [2160, 1080, 720, 576, 540, 480, 360, 240].first { text.contains("\($0)p") }
    }

    var bitrateMbps: Double? {
        let pattern = #"(?i)(\d+(?:[.,]\d+)?)\s*(Mbps|kbps|MB/s|kB/s)(?![A-Za-z])"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []),
              let match = regex.firstMatch(in: label, range: NSRange(label.startIndex..., in: label)),
              let valueRange = Range(match.range(at: 1), in: label),
              let unitRange = Range(match.range(at: 2), in: label),
              let value = Double(label[valueRange].replacingOccurrences(of: ",", with: ".")),
              value.isFinite, value > 0 else { return nil }
        switch label[unitRange].lowercased() {
        case "kbps": return value / 1000
        case "mb/s": return value * 8
        case "kb/s": return value * 8 / 1000
        default: return value
        }
    }

    var lowBandwidthRank: Double? {
        guard let url, let parsed = AddonAPI.webURL(url, secure: false) else { return nil }
        if let bitrateMbps { return bitrateMbps <= 1.5 ? bitrateMbps : nil }
        if let resolution { return resolution <= 480 ? 2 + Double(resolution) / 1000 : nil }
        if parsed.pathExtension.lowercased() == "m3u8" { return 3 }
        return nil
    }

    func likelyHasBurnedArabicSubtitles(addonName: String) -> Bool {
        let combined = [addonName, label, url ?? ""].joined(separator: " ").lowercased()
        if combined.contains("softsub") { return false }
        let keywords = [
            "ako", "arabseed", "shoof", "topcinema", "vidiplay", "txcima",
            "arabfleex", "esheeeq", "krmzy", "stardima", "dimatoon",
            "wecima", "mycima", "cimalek", "cimanow", "fushaar", "egybest",
            "fasel", "shahid", "cima4u", "akwam", "مترجم", "مدبلج", "hardsub"
        ]
        return keywords.contains { combined.contains($0) }
    }

    func qualitySortScore(mode: CinemaQualityMode, addonName: String) -> Int {
        guard let url, let parsed = AddonAPI.webURL(url, secure: false) else { return 999 }
        let isHLS = parsed.pathExtension.lowercased() == "m3u8"
        let isHardsub = likelyHasBurnedArabicSubtitles(addonName: addonName)
        let res = resolution

        switch mode {
        case .balanced:
            if res == 720 { return isHardsub ? 22 : 10 }
            if res == 1080 { return isHardsub ? 32 : 15 }
            if isHLS && res == nil { return 28 }
            if res == nil { return isHardsub ? 40 : 35 }
            if res == 576 || res == 540 || res == 480 { return 45 }
            if let res, res <= 360 { return 60 }
            if let res, res >= 2160 { return 70 }
            return 50
        case .high:
            if res == 1080 { return isHardsub ? 20 : 10 }
            if let res, res >= 2160 { return isHardsub ? 24 : 15 }
            if res == 720 { return isHardsub ? 32 : 25 }
            if isHLS && res == nil { return 40 }
            if res == nil { return 50 }
            if res == 576 || res == 540 || res == 480 { return 60 }
            if let res, res <= 360 { return 75 }
            return 55
        case .saver:
            if res == 480 || res == 540 || res == 576 { return 10 }
            if let res, res <= 360 { return 15 }
            if isHLS && res == nil { return 20 }
            if res == 720 { return 35 }
            if res == nil { return 45 }
            if res == 1080 { return 65 }
            if let res, res >= 2160 { return 85 }
            return 50
        }
    }

    var requestHeaders: [String: String] {
        behaviorHints?.proxyHeaders?.request ?? [:]
    }

    var hasCustomHeaders: Bool {
        let headers = behaviorHints?.proxyHeaders
        return !(headers?.request ?? [:]).isEmpty || !(headers?.response ?? [:]).isEmpty
    }

    var isDirectDownloadable: Bool {
        guard let url, let parsed = AddonAPI.webURL(url, secure: false) else { return false }
        let ext = parsed.pathExtension.lowercased()
        if ext == "m3u8" || ext == "mpd" { return false }
        let lower = parsed.absoluteString.lowercased()
        return !lower.contains(".m3u8?") && !lower.contains(".mpd?")
    }

    var isNonArabicOrEnglish: Bool {
        let text = [name, title, description].compactMap { $0 }.joined(separator: " ").lowercased()
        guard !text.isEmpty else { return false }
        let keepMarkers = [
            "arab", "عرب", "مترجم", "مدبلج", "🇸🇦", "🇪🇬", "🇦🇪",
            "english", "eng ", " eng", "[en]", "(en)", ".en.", "🇬🇧", "🇺🇸", "multi"
        ]
        if keepMarkers.contains(where: { text.contains($0) }) {
            return false
        }
        let foreignMarkers = [
            "spanish", "español", "espanol", "latino", "castellano", "🇪🇸", "🇲🇽",
            "hindi", "bollywood", "tamil", "telugu", "malayalam", "kannada", "punjabi", "🇮🇳",
            "french", "français", "francais", "vostfr", "truefrench", "vfq", "vff", "🇫🇷",
            "german", "deutsch", "🇩🇪",
            "italian", "italiano", "🇮🇹",
            "russian", "русский", "🇷🇺",
            "portuguese", "dublado", "🇵🇹", "🇧🇷",
            "polish", "🇵🇱",
            "dutch", "🇳🇱",
            "turkish", "🇹🇷",
            "korean", "🇰🇷",
            "japanese", "🇯🇵",
            "chinese", "mandarin", "thai", "vietnamese", "indonesian"
        ]
        return foreignMarkers.contains(where: { text.contains($0) })
    }
}

enum AddonAPI {
    enum Failure: Error { case invalidURL, unavailable, tooLarge }
    private static let session = URLSession(configuration: .ephemeral)

    static func manifestURL(_ input: String) -> URL? {
        let bomAndZeroWidth = CharacterSet(charactersIn: "\u{FEFF}\u{200B}\u{200C}\u{200D}")
        let cleaned = input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: bomAndZeroWidth)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: cleaned) else { return nil }
        guard parts.scheme?.lowercased() == "https", parts.url?.lastPathComponent == "manifest.json",
              parts.host?.isEmpty == false, parts.user == nil, parts.password == nil, parts.fragment == nil else { return nil }
        return parts.url
    }

    static func webURL(_ input: String, secure: Bool) -> URL? {
        guard let parts = URLComponents(string: input),
              parts.host?.isEmpty == false, parts.user == nil, parts.password == nil,
              let scheme = parts.scheme?.lowercased(), scheme == "https" || (!secure && scheme == "http") else { return nil }
        return parts.url
    }

    static func vlcURL(for originalURL: URL) -> URL? {
        var components = URLComponents()
        components.scheme = "vlc-x-callback"
        components.host = "x-callback-url"
        components.path = "/stream"
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+?#%")
        guard let value = originalURL.absoluteString.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        components.percentEncodedQuery = "url=" + value
        return components.url
    }

    static func manifestList(_ source: String) -> [URL] {
        source.split(whereSeparator: \.isNewline)
            .compactMap { manifestURL(String($0)) }
    }

    static func endpoint(_ manifestURL: URL, resource: String, type: String, id: String) throws -> URL {
        guard var parts = URLComponents(url: manifestURL, resolvingAgainstBaseURL: false) else { throw Failure.invalidURL }
        var segment = CharacterSet.urlPathAllowed
        segment.remove(charactersIn: "/%?#")
        let segments = [resource, type, id + ".json"].compactMap { $0.addingPercentEncoding(withAllowedCharacters: segment) }
        guard segments.count == 3, !type.isEmpty, !id.isEmpty else { throw Failure.invalidURL }
        parts.percentEncodedPath = String(parts.percentEncodedPath.dropLast("manifest.json".count)) + segments.joined(separator: "/")
        guard let url = parts.url else { throw Failure.invalidURL }
        return url
    }

    static func manifest(at url: URL) async throws -> AddonManifest {
        try await decode(url)
    }

    static func catalog(_ addon: CinemaAddon, _ catalog: AddonCatalog) async throws -> [AddonCatalogTitle] {
        struct Response: Decodable { let metas: [AddonCatalogTitle] }
        let result: Response = try await decode(endpoint(addon.manifestURL, resource: "catalog", type: catalog.type, id: catalog.id))
        return result.metas
    }

    static func episodes(_ addon: CinemaAddon, type: String, id: String) async throws -> [AddonEpisode] {
        struct Metadata: Decodable { let videos: [AddonEpisode]? }
        struct Response: Decodable { let meta: Metadata }
        let result: Response = try await decode(endpoint(addon.manifestURL, resource: "meta", type: type, id: id))
        return result.meta.videos ?? []
    }

    static func streams(_ addon: CinemaAddon, type: String, id: String) async throws -> [AddonStream] {
        struct Response: Decodable { let streams: [AddonStream] }
        let result: Response = try await decode(endpoint(addon.manifestURL, resource: "stream", type: type, id: id))
        return result.streams
    }

    static func subtitles(_ addon: CinemaAddon, type: String, id: String) async throws -> [AddonSubtitle] {
        struct Response: Decodable { let subtitles: [AddonSubtitle] }
        let result: Response = try await decode(endpoint(addon.manifestURL, resource: "subtitles", type: type, id: id))
        return result.subtitles
    }

    static func subtitleData(_ url: URL) async throws -> Data {
        try await bytes(url, maxCount: 2_000_000, accept: "*/*", allowHTTP: true)
    }

    /// Queries all installed subtitle add-ons and returns numbered, deduplicated subtitle options.
    static func fetchSubtitleOptions(from addons: [CinemaAddon], type: String, id: String) async -> [CinemaSubtitleOption] {
        guard !addons.isEmpty, !id.isEmpty else { return [] }
        let fetched: [AddonSubtitle] = await withTaskGroup(of: [AddonSubtitle].self) { group in
            for addon in addons {
                let host = addon.manifestURL.host?.lowercased() ?? ""
                let looksLikeSubAddon = host.contains("subdl") || host.contains("sub")
                let supportsSubs = addon.manifest.supports("subtitles", type: type, id: id)
                guard supportsSubs || (addon.manifest.resources.isEmpty && looksLikeSubAddon) else { continue }
                group.addTask {
                    var activeAddon = addon
                    if activeAddon.manifest.resources.isEmpty,
                       let refreshed = try? await manifest(at: activeAddon.manifestURL) {
                        activeAddon.manifest = refreshed
                        guard activeAddon.manifest.supports("subtitles", type: type, id: id) else { return [] }
                    }
                    return (try? await subtitles(activeAddon, type: type, id: id)) ?? []
                }
            }
            var collected: [AddonSubtitle] = []
            for await batch in group {
                collected.append(contentsOf: batch)
            }
            return collected
        }
        return AddonSubtitle.buildOptions(from: fetched)
    }

    /// Queries all installed subtitle add-ons (including refreshing uninitialized SubDL-like manifests)
    /// and returns deduplicated subtitles with Arabic entries prioritized first.
    static func fetchArabicSubtitles(from addons: [CinemaAddon], type: String, id: String) async -> [AddonSubtitle] {
        guard !addons.isEmpty, !id.isEmpty else { return [] }
        let fetched: [AddonSubtitle] = await withTaskGroup(of: [AddonSubtitle].self) { group in
            for addon in addons {
                let host = addon.manifestURL.host?.lowercased() ?? ""
                let looksLikeSubAddon = host.contains("subdl") || host.contains("sub")
                let supportsSubs = addon.manifest.supports("subtitles", type: type, id: id)
                guard supportsSubs || (addon.manifest.resources.isEmpty && looksLikeSubAddon) else { continue }
                group.addTask {
                    var activeAddon = addon
                    if activeAddon.manifest.resources.isEmpty,
                       let refreshed = try? await manifest(at: activeAddon.manifestURL) {
                        activeAddon.manifest = refreshed
                        guard activeAddon.manifest.supports("subtitles", type: type, id: id) else { return [] }
                    }
                    return (try? await subtitles(activeAddon, type: type, id: id)) ?? []
                }
            }
            var collected: [AddonSubtitle] = []
            for await batch in group {
                collected.append(contentsOf: batch)
            }
            return collected
        }
        var seen = Set<String>()
        let unique = fetched.filter { sub in
            guard let key = sub.playbackURL?.absoluteString else { return false }
            return seen.insert(key).inserted
        }
        let arabic = unique.filter(\.isArabic)
        return arabic.isEmpty ? unique : arabic
    }

    /// Tries up to 4 candidate subtitle URLs in order until one downloads and parses into valid cues.
    static func loadFirstWorkingSubtitle(from candidates: [URL]) async -> (url: URL, cues: [SubtitleCue])? {
        for url in candidates.prefix(4) {
            if Task.isCancelled { return nil }
            guard let data = try? await subtitleData(url) else { continue }
            let parsed = SRTSubtitleParser.parse(data: data)
            if !parsed.isEmpty {
                return (url, parsed)
            }
        }
        return nil
    }

    private static func decode<Value: Decodable>(_ url: URL) async throws -> Value {
        let data = try await bytes(url, maxCount: 2_000_000, accept: "application/json", allowHTTP: false)
        return try JSONDecoder().decode(Value.self, from: data)
    }

    private static func bytes(_ url: URL, maxCount: Int, accept: String, allowHTTP: Bool) async throws -> Data {
        let scheme = url.scheme?.lowercased()
        guard scheme == "https" || (allowHTTP && scheme == "http") else { throw Failure.invalidURL }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue(accept, forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.bytes(for: request)
        let finalScheme = (response as? HTTPURLResponse)?.url?.scheme?.lowercased()
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              finalScheme == "https" || (allowHTTP && finalScheme == "http") else { throw Failure.unavailable }
        guard http.expectedContentLength <= Int64(maxCount) else { throw Failure.tooLarge }
        var data = Data()
        for try await byte in bytes {
            guard data.count < maxCount else { throw Failure.tooLarge }
            data.append(byte)
        }
        return data
    }
}

@MainActor
final class CinemaAddonStore: ObservableObject {
    private static let account = "cinema.stremio-addons"
    private static let hiddenCatalogsDefaultsKey = "cinema.hiddenCatalogKeys.v1"
    @Published private(set) var addons: [CinemaAddon] = []
    @Published private(set) var hiddenCatalogKeys: Set<String> = []

    init() {
        reload()
        let savedHidden = UserDefaults.standard.stringArray(forKey: Self.hiddenCatalogsDefaultsKey) ?? []
        hiddenCatalogKeys = Set(savedHidden)
    }

    static func catalogKey(addon: CinemaAddon, catalog: AddonCatalog) -> String {
        "\(addon.manifestURL.host?.lowercased() ?? addon.id.uuidString):\(catalog.type.lowercased()):\(catalog.id.lowercased())"
    }

    func isCatalogHidden(addon: CinemaAddon, catalog: AddonCatalog) -> Bool {
        hiddenCatalogKeys.contains(Self.catalogKey(addon: addon, catalog: catalog))
    }

    func hideCatalog(addon: CinemaAddon, catalog: AddonCatalog) {
        let key = Self.catalogKey(addon: addon, catalog: catalog)
        if hiddenCatalogKeys.insert(key).inserted {
            UserDefaults.standard.set(Array(hiddenCatalogKeys).sorted(), forKey: Self.hiddenCatalogsDefaultsKey)
        }
    }

    func hideCatalogs(_ pairs: [(CinemaAddon, AddonCatalog)]) {
        var changed = false
        for (addon, catalog) in pairs {
            if hiddenCatalogKeys.insert(Self.catalogKey(addon: addon, catalog: catalog)).inserted {
                changed = true
            }
        }
        if changed {
            UserDefaults.standard.set(Array(hiddenCatalogKeys).sorted(), forKey: Self.hiddenCatalogsDefaultsKey)
        }
    }

    func restoreHiddenCatalogs() {
        hiddenCatalogKeys = []
        UserDefaults.standard.removeObject(forKey: Self.hiddenCatalogsDefaultsKey)
    }

    func reload() {
        if let value = KeychainHelper.read(account: Self.account),
           let data = value.data(using: .utf8),
           let saved = try? JSONDecoder().decode([CinemaAddon].self, from: data) {
            addons = saved
        } else {
            addons = []
        }
    }

    func update(_ addon: CinemaAddon) -> Bool {
        var updated = addons
        if let index = updated.firstIndex(where: { $0.id == addon.id }) {
            updated[index] = addon
        } else {
            updated.append(addon)
        }
        return save(updated)
    }

    func addManifestURLs(_ urls: [URL]) -> [CinemaAddon]? {
        var known = Set(addons.map { $0.manifestURL.absoluteString })
        let added = urls.filter { known.insert($0.absoluteString).inserted }.map { url in
            CinemaAddon(id: UUID(), manifestURL: url,
                        manifest: AddonManifest(name: url.host ?? "Add-on", resources: [],
                                                types: nil, idPrefixes: nil, catalogs: nil))
        }
        if added.isEmpty { return [] }
        return save(addons + added) ? added : nil
    }

    func applyManifest(_ manifest: AddonManifest, to record: CinemaAddon) {
        guard let current = addons.first(where: { $0.id == record.id }),
              current.manifestURL.absoluteString == record.manifestURL.absoluteString else { return }
        _ = update(CinemaAddon(id: current.id, manifestURL: current.manifestURL, manifest: manifest))
    }

    func remove(_ id: UUID) -> Bool {
        save(addons.filter { $0.id != id })
    }

    func clear() { _ = save([]) }

    private func save(_ next: [CinemaAddon]) -> Bool {
        guard let bytes = try? JSONEncoder().encode(next),
              let value = String(data: bytes, encoding: .utf8),
              KeychainHelper.save(next.isEmpty ? "" : value, account: Self.account) else { return false }
        addons = next
        return true
    }
}

struct CinemaSetupBundle: Codable, Equatable {
    var tmdbToken: String?
    var omdbKey: String?
    var addons: [String]?
    var lowBandwidth: Bool?
}

enum CinemaSetupImporter {
    static func stripBOM(from data: Data) -> Data {
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            return Data(data.dropFirst(3))
        }
        return data
    }

    static func sanitizedAddons(from bundle: CinemaSetupBundle) -> [URL] {
        var seen = Set<String>()
        return (bundle.addons ?? [])
            .compactMap { AddonAPI.manifestURL($0) }
            .filter { seen.insert($0.absoluteString).inserted }
    }

    static func parse(data: Data) -> CinemaSetupBundle? {
        let cleaned = stripBOM(from: data)
        guard !cleaned.isEmpty else { return nil }

        if let decoded = try? JSONDecoder().decode(CinemaSetupBundle.self, from: cleaned) {
            let hasTMDB = !(decoded.tmdbToken?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            let hasOMDb = !(decoded.omdbKey?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            let validAddons = sanitizedAddons(from: decoded)
            if hasTMDB || hasOMDb || !validAddons.isEmpty {
                return CinemaSetupBundle(
                    tmdbToken: hasTMDB ? decoded.tmdbToken?.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                    omdbKey: hasOMDb ? decoded.omdbKey?.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                    addons: validAddons.isEmpty ? nil : validAddons.map(\.absoluteString),
                    lowBandwidth: decoded.lowBandwidth
                )
            }
            return nil
        }

        guard let text = String(data: cleaned, encoding: .utf8) else { return nil }
        let urls = AddonAPI.manifestList(text)
        var seen = Set<String>()
        let unique = urls.filter { seen.insert($0.absoluteString).inserted }
        guard !unique.isEmpty else { return nil }
        return CinemaSetupBundle(tmdbToken: nil, omdbKey: nil, addons: unique.map(\.absoluteString), lowBandwidth: nil)
    }
}
