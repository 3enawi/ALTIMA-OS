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

    var hasCustomHeaders: Bool {
        let headers = behaviorHints?.proxyHeaders
        return !(headers?.request ?? [:]).isEmpty || !(headers?.response ?? [:]).isEmpty
    }
}

enum AddonAPI {
    enum Failure: Error { case invalidURL, unavailable, tooLarge }
    private static let session = URLSession(configuration: .ephemeral)

    static func manifestURL(_ input: String) -> URL? {
        guard var parts = URLComponents(string: input.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        if parts.scheme?.lowercased() == "stremio" { parts.scheme = "https" }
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

    static func upgradedURL(_ url: URL) -> URL? {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "http" else { return nil }
        parts.scheme = "https"
        if parts.port == 80 { parts.port = nil }
        return parts.url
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
        try await bytes(url, maxCount: 2_000_000, accept: "*/*")
    }

    private static func decode<Value: Decodable>(_ url: URL) async throws -> Value {
        let data = try await bytes(url, maxCount: 2_000_000, accept: "application/json")
        return try JSONDecoder().decode(Value.self, from: data)
    }

    private static func bytes(_ url: URL, maxCount: Int, accept: String) async throws -> Data {
        guard url.scheme?.lowercased() == "https" else { throw Failure.invalidURL }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue(accept, forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              http.url?.scheme?.lowercased() == "https" else { throw Failure.unavailable }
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
