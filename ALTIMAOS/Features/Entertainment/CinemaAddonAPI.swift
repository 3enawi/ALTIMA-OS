import Foundation
import Combine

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
    let type: String
    let id: String
    let name: String?

    var isLive: Bool {
        let type = type.lowercased()
        if ["tv", "tv_channel", "channel", "channels", "iptv", "live", "livetv", "live_tv"].contains(type) {
            return true
        }
        let label = (name ?? "").lowercased()
        return label.contains("live tv") || label.contains("live channels")
            || label.contains("بث مباشر") || label.contains("قنوات مباشرة")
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

    var displayLanguage: String {
        if isArabic { return "العربية" }
        let trimmed = (lang ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : trimmed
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

    var requestHeaders: [String: String] {
        behaviorHints?.proxyHeaders?.request ?? [:]
    }

    var hasCustomHeaders: Bool {
        let headers = behaviorHints?.proxyHeaders
        return !(headers?.request ?? [:]).isEmpty || !(headers?.response ?? [:]).isEmpty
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
    @Published private(set) var addons: [CinemaAddon] = []

    init() { reload() }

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
