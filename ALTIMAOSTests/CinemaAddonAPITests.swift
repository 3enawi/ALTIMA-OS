import XCTest
@testable import ALTIMAOS

final class CinemaAddonAPITests: XCTestCase {
    func testConfiguredPathPreservesEncodingAndQuery() throws {
        let manifest = try XCTUnwrap(AddonAPI.manifestURL("stremio://example.org/%7B%22profile%22%3A%22test%22%7D/manifest.json?lang=ar"))
        let endpoint = try AddonAPI.endpoint(manifest, resource: "stream", type: "series", id: "tt1234567:2:5")
        XCTAssertEqual(endpoint.absoluteString, "https://example.org/%7B%22profile%22%3A%22test%22%7D/stream/series/tt1234567:2:5.json?lang=ar")
    }

    func testManifestFiltersResourceAndIdentifier() throws {
        let json = """
        {"name":"Sample","resources":["catalog",{"name":"stream","types":["movie"],"idPrefixes":["tt"]}]}
        """
        let manifest = try JSONDecoder().decode(AddonManifest.self, from: Data(json.utf8))
        XCTAssertTrue(manifest.supports("stream", type: "movie", id: "tt1234567"))
        XCTAssertFalse(manifest.supports("stream", type: "series", id: "tt1234567"))
        XCTAssertFalse(manifest.supports("stream", type: "movie", id: "custom:123"))
    }

    func testHTTPSUpgradePreservesSignedPathAndQuery() throws {
        let plain = try XCTUnwrap(URL(string: "http://example.org:80/live/channel.m3u8?token=example"))
        let secure = try XCTUnwrap(AddonAPI.upgradedURL(plain))
        XCTAssertEqual(secure.absoluteString, "https://example.org/live/channel.m3u8?token=example")
    }
}
