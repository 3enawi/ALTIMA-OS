import XCTest
@testable import ALTIMAOS

final class CinemaWatchStoreTests: XCTestCase {
    @MainActor
    func testFavoritesAndLastChannelSurviveReload() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = CinemaSourceReference(title: "First", type: "tv", videoID: "a", addonID: nil, live: true)
        let second = CinemaSourceReference(title: "Second", type: "tv", videoID: "b", addonID: nil, live: true)
        let store = CinemaWatchStore(defaults: defaults)
        store.toggleFavorite(first)
        store.toggleFavorite(second)
        store.rememberChannel(first)
        store.rememberChannel(second)
        let reloaded = CinemaWatchStore(defaults: defaults)
        XCTAssertEqual(reloaded.favorites.map(\.id), [first.id, second.id])
        XCTAssertEqual(reloaded.previousChannelID, first.id)
    }

    @MainActor
    func testResumeRemovesCompletedVideosAndIgnoresLiveChannels() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CinemaWatchStore(defaults: defaults)
        let video = CinemaSourceReference(title: "Episode", type: "series", videoID: "tt01:1:2", addonID: nil, live: false)
        let channel = CinemaSourceReference(title: "Channel", type: "tv", videoID: "tv1", addonID: nil, live: true)
        store.saveProgress(video, seconds: 36, duration: 100)
        store.saveProgress(channel, seconds: 40, duration: 0)
        XCTAssertEqual(CinemaWatchStore(defaults: defaults).recent.map(\.position), [36])
        store.saveProgress(video, seconds: 97, duration: 100)
        XCTAssertTrue(store.recent.isEmpty)
    }
}
