import Foundation

enum CatalogMediaKind: String, Hashable, Codable {
    static let fallbackKey = CodingUserInfoKey(rawValue: "catalogMediaType")
    case movie
    case tv
}

struct CatalogTitle: Decodable, Identifiable, Hashable {
    let tmdbID: Int
    var id: String { mediaType.rawValue + ":" + String(tmdbID) }
    let mediaType: CatalogMediaKind
    let name: String
    let year: String?
    let posterPath: String?
    let overview: String?

    var posterURL: URL? {
        guard let posterPath, posterPath.hasPrefix("/") else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w342")?.appendingPathComponent(String(posterPath.dropFirst()))
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, name, overview, adult
        case mediaType = "media_type"
        case posterPath = "poster_path"
        case releaseDate = "release_date"
        case firstAirDate = "first_air_date"
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        tmdbID = try values.decode(Int.self, forKey: .id)
        if try values.decodeIfPresent(Bool.self, forKey: .adult) == true {
            throw CatalogAPI.Failure.unavailable
        }
        if let kind = try values.decodeIfPresent(CatalogMediaKind.self, forKey: .mediaType) {
            mediaType = kind
        } else if let key = CatalogMediaKind.fallbackKey, let kind = decoder.userInfo[key] as? CatalogMediaKind {
            mediaType = kind
        } else {
            throw CatalogAPI.Failure.unavailable
        }
        if let title = try values.decodeIfPresent(String.self, forKey: .title) {
            name = title
        } else {
            name = try values.decode(String.self, forKey: .name)
        }
        let release = try values.decodeIfPresent(String.self, forKey: .releaseDate)
            ?? values.decodeIfPresent(String.self, forKey: .firstAirDate)
        if let release, release.count >= 4 {
            year = String(release.prefix(4))
        } else {
            year = nil
        }
        posterPath = try values.decodeIfPresent(String.self, forKey: .posterPath)
        overview = try values.decodeIfPresent(String.self, forKey: .overview)
    }
}

struct CatalogPage: Decodable {
    private struct Entry: Decodable {
        let title: CatalogTitle?
        init(from decoder: Decoder) {
            title = try? CatalogTitle(from: decoder)
        }
    }

    let titles: [CatalogTitle]
    let page: Int
    let totalPages: Int

    private enum CodingKeys: String, CodingKey {
        case results, page
        case totalPages = "total_pages"
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        titles = try values.decode([Entry].self, forKey: .results).compactMap(\.title)
        page = try values.decode(Int.self, forKey: .page)
        totalPages = try values.decode(Int.self, forKey: .totalPages)
    }
}

struct CatalogDetails: Decodable {
    let overview: String?
    let externalIDs: ExternalIDs?
    let seasons: [CatalogSeason]?

    struct ExternalIDs: Decodable {
        let imdbID: String?
        enum CodingKeys: String, CodingKey { case imdbID = "imdb_id" }
    }

    enum CodingKeys: String, CodingKey {
        case overview, seasons
        case externalIDs = "external_ids"
    }
}

struct CatalogSeason: Decodable, Identifiable {
    let name: String
    let number: Int
    var id: Int { number }
    enum CodingKeys: String, CodingKey { case name, number = "season_number" }
}

struct CatalogEpisode: Decodable, Identifiable, Equatable {
    let id: Int
    let name: String
    let number: Int
    let overview: String?
    enum CodingKeys: String, CodingKey { case id, name, overview, number = "episode_number" }
}

struct CatalogRating: Decodable {
    let imdbRating: String?
    let ratings: [Rating]?
    let response: String?

    struct Rating: Decodable, Identifiable {
        let source: String
        let value: String
        var id: String { source }
        enum CodingKeys: String, CodingKey { case source = "Source", value = "Value" }
    }

    enum CodingKeys: String, CodingKey {
        case imdbRating
        case ratings = "Ratings"
        case response = "Response"
    }
}

struct CatalogAPI {
    static let tmdbAccount = "catalog.tmdb-read-token"
    static let omdbAccount = "catalog.omdb-key"

    enum Failure: Error {
        case invalidCredentials, rateLimited, unavailable, ratingUnavailable
    }

    let token: String
    let omdbKey: String
    let language: String

    private static let session = URLSession(configuration: .ephemeral)

    func titles(query: String, page: Int, kind: CatalogMediaKind? = nil) async throws -> CatalogPage {
        let path = query.isEmpty ? "/3/trending/\(kind?.rawValue ?? "all")/week"
            : "/3/search/\(kind?.rawValue ?? "multi")"
        var options = [URLQueryItem(name: "page", value: String(page))]
        if !query.isEmpty {
            options += [
                URLQueryItem(name: "query", value: query),
                URLQueryItem(name: "include_adult", value: "false")
            ]
        }
        return try await tmdb(path, options: options, fallbackKind: kind)
    }

    func details(for title: CatalogTitle) async throws -> CatalogDetails {
        try await tmdb("/3/\(title.mediaType.rawValue)/\(title.tmdbID)", options: [
            URLQueryItem(name: "append_to_response", value: "external_ids")
        ])
    }

    func episodes(for title: CatalogTitle, season: Int) async throws -> [CatalogEpisode] {
        struct SeasonResponse: Decodable { let episodes: [CatalogEpisode] }
        let details: SeasonResponse = try await tmdb("/3/tv/\(title.tmdbID)/season/\(season)")
        return details.episodes
    }

    func rating(imdbID: String) async throws -> CatalogRating {
        let request = try request(host: "www.omdbapi.com", path: "/", options: [
            URLQueryItem(name: "apikey", value: omdbKey),
            URLQueryItem(name: "i", value: imdbID)
        ])
        let rating: CatalogRating = try await decode(request)
        guard rating.response == "True" else { throw Failure.ratingUnavailable }
        return rating
    }

    private func tmdb<Value: Decodable>(_ path: String, options: [URLQueryItem] = [],
                                        fallbackKind: CatalogMediaKind? = nil) async throws -> Value {
        guard !token.isEmpty else { throw Failure.invalidCredentials }
        var request = try request(host: "api.themoviedb.org", path: path,
                                  options: options + [URLQueryItem(name: "language", value: language)])
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        return try await decode(request, fallbackKind: fallbackKind)
    }

    private func request(host: String, path: String, options: [URLQueryItem]) throws -> URLRequest {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        components.queryItems = options
        guard let url = components.url else { throw Failure.unavailable }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func decode<Value: Decodable>(_ request: URLRequest,
                                           fallbackKind: CatalogMediaKind? = nil) async throws -> Value {
        let (data, response) = try await Self.session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw Failure.unavailable }
        switch response.statusCode {
        case 200..<300:
            let decoder = JSONDecoder()
            if let key = CatalogMediaKind.fallbackKey, let fallbackKind { decoder.userInfo[key] = fallbackKind }
            return try decoder.decode(Value.self, from: data)
        case 401, 403: throw Failure.invalidCredentials
        case 429: throw Failure.rateLimited
        default: throw Failure.unavailable
        }
    }
}
