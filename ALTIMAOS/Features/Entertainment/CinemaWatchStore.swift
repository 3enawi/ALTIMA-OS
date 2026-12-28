import Foundation
import Combine

struct CinemaSourceReference: Codable, Identifiable, Equatable {
    let title: String
    let type: String
    let videoID: String
    let addonID: UUID?
    let live: Bool

    var id: String { "\(addonID?.uuidString ?? "")|\(type)|\(videoID)" }
}

struct CinemaContinueItem: Codable, Identifiable {
    let source: CinemaSourceReference
    let position: Double
    var id: String { source.id }
}

@MainActor
final class CinemaWatchStore: ObservableObject {
    @Published private(set) var favorites: [CinemaSourceReference]
    @Published private(set) var recent: [CinemaContinueItem]

    private let defaults: UserDefaults
    private static let favoritesKey = "cinema.live-favorites"
    private static let recentKey = "cinema.continue-online"
    private static let activeChannelKey = "cinema.current-channel"
    private static let previousChannelKey = "cinema.previous-channel"

    var previousChannelID: String? { defaults.string(forKey: Self.previousChannelKey) }

    func rememberChannel(_ channel: CinemaSourceReference) {
        guard channel.live, favorites.contains(where: { $0.id == channel.id }) else { return }
        let previous = defaults.string(forKey: Self.activeChannelKey)
        guard previous != channel.id else { return }
        defaults.set(previous, forKey: Self.previousChannelKey)
        defaults.set(channel.id, forKey: Self.activeChannelKey)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let decoder = JSONDecoder()
        favorites = defaults.data(forKey: Self.favoritesKey).flatMap {
            try? decoder.decode([CinemaSourceReference].self, from: $0)
        } ?? []
        recent = defaults.data(forKey: Self.recentKey).flatMap {
            try? decoder.decode([CinemaContinueItem].self, from: $0)
        } ?? []
    }

    func toggleFavorite(_ channel: CinemaSourceReference) {
        guard channel.live else { return }
        if favorites.contains(where: { $0.id == channel.id }) {
            favorites.removeAll { $0.id == channel.id }
        } else {
            favorites.append(channel)
        }
        defaults.set(try? JSONEncoder().encode(favorites), forKey: Self.favoritesKey)
    }

    func saveProgress(_ source: CinemaSourceReference, seconds: Double, duration: Double) {
        guard !source.live, seconds.isFinite, seconds >= 0 else { return }
        recent.removeAll { $0.id == source.id }
        if seconds >= 5 && !(duration.isFinite && duration > 0 && duration - seconds <= 5) {
            recent.insert(CinemaContinueItem(source: source, position: seconds), at: 0)
            recent = Array(recent.prefix(30))
        }
        defaults.set(try? JSONEncoder().encode(recent), forKey: Self.recentKey)
    }

    func clear() {
        favorites = []
        recent = []
        defaults.removeObject(forKey: Self.favoritesKey)
        defaults.removeObject(forKey: Self.recentKey)
        defaults.removeObject(forKey: Self.activeChannelKey)
        defaults.removeObject(forKey: Self.previousChannelKey)
    }
}

struct CinemaPlayableSource {
    let url: URL
    let stream: AddonStream
}

enum CinemaSourceResolver {
    static func sources(for reference: CinemaSourceReference, addons: [CinemaAddon]) async -> [CinemaPlayableSource] {
        await withTaskGroup(of: [AddonStream].self) { group in
            for addon in addons where addon.id == reference.addonID ||
                addon.manifest.supports("stream", type: reference.type, id: reference.videoID) {
                group.addTask {
                    (try? await AddonAPI.streams(addon, type: reference.type, id: reference.videoID)) ?? []
                }
            }
            var results: [CinemaPlayableSource] = []
            var known = Set<String>()
            for await batch in group {
                for stream in batch where !stream.hasCustomHeaders {
                    guard let raw = stream.url, let url = AddonAPI.webURL(raw, secure: false),
                          known.insert(raw).inserted else { continue }
                    results.append(CinemaPlayableSource(url: url, stream: stream))
                }
            }
            return results
        }
    }

    static func pick(from sources: [CinemaPlayableSource], lowBandwidth: Bool) -> CinemaPlayableSource? {
        if lowBandwidth {
            return sources.filter { $0.stream.lowBandwidthRank != nil }.min {
                ($0.stream.lowBandwidthRank ?? .infinity) < ($1.stream.lowBandwidthRank ?? .infinity)
            }
        }
        return sources.first(where: { $0.url.scheme?.lowercased() == "https" }) ?? sources.first
    }
}
