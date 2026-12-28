import XCTest
@testable import ALTIMAOS

final class CinemaAddonAPITests: XCTestCase {
    func testConfiguredPathPreservesEncodingAndQuery() throws {
        let manifest = try XCTUnwrap(AddonAPI.manifestURL("https://example.org/%7B%22profile%22%3A%22test%22%7D/manifest.json?lang=ar"))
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

    func testLiveCatalogsStaySeparateFromMoviesAndSeries() {
        XCTAssertTrue(AddonCatalog(type: "tv", id: "channels", name: nil).isLive)
        XCTAssertTrue(AddonCatalog(type: "custom", id: "live", name: "Live Channels").isLive)
        XCTAssertFalse(AddonCatalog(type: "series", id: "tv-series", name: "TV Series").isLive)
        XCTAssertFalse(AddonCatalog(type: "movie", id: "latest", name: nil).isLive)
    }

    func testNativePlaybackKeepsTheOriginalHTTPURL() throws {
        let original = "http://example.org:8080/live/test.m3u8?signature=a%2Bb&quality=360"
        let url = try XCTUnwrap(URL(string: original))
        let item = try XCTUnwrap(LocalMediaItem.addonStream(url: url, title: "Public test pattern",
                                                            subtitle: nil, lowBandwidth: true))
        XCTAssertEqual(item.url.absoluteString, original)
        XCTAssertEqual(item.lowBandwidth, true)
    }

    func testExplicitCompatibilitySelectionAcceptsHTTPS() throws {
        let url = try XCTUnwrap(URL(string: "https://example.org/sample.mkv"))
        let item = LocalMediaItem.addonStream(url: url, title: "Sample", subtitle: nil, lowBandwidth: false,
                                             compatibilityDecoder: true)
        XCTAssertEqual(item?.compatibilityDecoder, true)
        XCTAssertEqual(item?.url, url)
    }

    func testVLCReceivesOriginalHTTPURLWithQueryIntact() throws {
        let value = "http://example.org:80/live/channel.m3u8?key=a%2Bb&quality=480"
        let original = try XCTUnwrap(URL(string: value))
        let vlc = try XCTUnwrap(AddonAPI.vlcURL(for: original))
        let query = URLComponents(url: vlc, resolvingAgainstBaseURL: false)?.queryItems
        XCTAssertEqual(query?.first(where: { $0.name == "url" })?.value, value)
    }

    func testImportRetainsEncodedConfiguration() throws {
        let original = "https://example.org/%7B%22profile%22%3A%22test%22%7D/manifest.json"
        XCTAssertEqual(AddonAPI.manifestList(original + "\r\n").first?.absoluteString, original)
    }

    func testWeakConnectionSelectionSkipsHeavyAndUnknownFixedStreams() throws {
        let json = """
        [
          {"name":"480p","url":"http://example.org/live.m3u8"},
          {"name":"1080p","url":"https://example.org/video.mp4"},
          {"name":"480p at 10 MB/s","url":"https://example.org/video.mp4"},
          {"name":"1280 kbps","url":"https://example.org/video.mp4"},
          {"name":"Unknown","url":"https://example.org/video.mp4"}
        ]
        """
        let sources = try JSONDecoder().decode([AddonStream].self, from: Data(json.utf8))
        XCTAssertNotNil(sources[0].lowBandwidthRank)
        XCTAssertNil(sources[1].lowBandwidthRank)
        XCTAssertNil(sources[2].lowBandwidthRank)
        XCTAssertEqual(sources[3].lowBandwidthRank, 1.28)
        XCTAssertNil(sources[4].lowBandwidthRank)
    }

    func testStreamWithCustomHeadersRemainsPlayableAndRanked() throws {
        let json = """
        {
          "name": "480p",
          "url": "http://example.org/live/stream.m3u8",
          "behaviorHints": {
            "proxyHeaders": {
              "request": {
                "Referer": "https://example.org/",
                "User-Agent": "AltimaTest/1.0"
              }
            }
          }
        }
        """
        let stream = try JSONDecoder().decode(AddonStream.self, from: Data(json.utf8))
        XCTAssertTrue(stream.hasCustomHeaders)
        XCTAssertEqual(stream.requestHeaders["Referer"], "https://example.org/")
        XCTAssertEqual(stream.requestHeaders["User-Agent"], "AltimaTest/1.0")
        XCTAssertNotNil(stream.lowBandwidthRank)
        let url = try XCTUnwrap(URL(string: try XCTUnwrap(stream.url)))
        let item = try XCTUnwrap(LocalMediaItem.addonStream(url: url, title: "Live", subtitle: nil,
                                                            lowBandwidth: true, requestHeaders: stream.requestHeaders))
        XCTAssertEqual(item.requestHeaders?["Referer"], "https://example.org/")
        XCTAssertEqual(item.requestHeaders?["User-Agent"], "AltimaTest/1.0")
    }

    func testCompatibilitySelectionAcceptsHTTPAndHTTPS() throws {
        let httpURL = try XCTUnwrap(URL(string: "http://example.org:8080/live/stream.mkv?token=a%2Bb"))
        let item = try XCTUnwrap(LocalMediaItem.addonStream(url: httpURL, title: "HTTP MKV", subtitle: nil,
                                                            lowBandwidth: false, compatibilityDecoder: true))
        XCTAssertEqual(item.compatibilityDecoder, true)
        XCTAssertEqual(item.url.absoluteString, httpURL.absoluteString)
    }

    func testArabicSubtitleLanguageMatching() {
        XCTAssertTrue(AddonSubtitle(id: "1", url: "https://example.org/1.srt", lang: "ar").isArabic)
        XCTAssertTrue(AddonSubtitle(id: "2", url: "https://example.org/2.srt", lang: "ara").isArabic)
        XCTAssertTrue(AddonSubtitle(id: "3", url: "https://example.org/3.srt", lang: "arb").isArabic)
        XCTAssertTrue(AddonSubtitle(id: "4", url: "https://example.org/4.srt", lang: "ar-SA").isArabic)
        XCTAssertTrue(AddonSubtitle(id: "5", url: "https://example.org/5.srt", lang: "Arabic").isArabic)
        XCTAssertTrue(AddonSubtitle(id: "6", url: "https://example.org/6.srt", lang: "العربية").isArabic)
        XCTAssertFalse(AddonSubtitle(id: "7", url: "https://example.org/7.srt", lang: "en").isArabic)
        XCTAssertFalse(AddonSubtitle(id: "8", url: "https://example.org/8.srt", lang: "fr").isArabic)
        XCTAssertEqual(AddonSubtitle(id: "1", url: "https://example.org/1.srt", lang: "ara").displayLanguage, "العربية")
    }

    func testSetupImporterParsesJSONWithBOM() throws {
        let json = """
        {"tmdbToken":"sample_token","omdbKey":"sample_omdb","lowBandwidth":true,"addons":["https://example.org/a/manifest.json","https://example.org/b/manifest.json","https://example.org/a/manifest.json"]}
        """
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(contentsOf: json.utf8)
        let bundle = try XCTUnwrap(CinemaSetupImporter.parse(data: data))
        XCTAssertEqual(bundle.tmdbToken, "sample_token")
        XCTAssertEqual(bundle.omdbKey, "sample_omdb")
        XCTAssertEqual(bundle.lowBandwidth, true)
        XCTAssertEqual(bundle.addons?.count, 2)
    }

    func testSetupImporterParsesMultilineTextWithBOMAndCRLF() throws {
        let text = "\u{FEFF}https://example.org/one/manifest.json\r\n  \r\nhttps://example.org/two/manifest.json\r\nhttps://example.org/one/manifest.json\r\n"
        let bundle = try XCTUnwrap(CinemaSetupImporter.parse(data: Data(text.utf8)))
        XCTAssertNil(bundle.tmdbToken)
        XCTAssertEqual(bundle.addons, [
            "https://example.org/one/manifest.json",
            "https://example.org/two/manifest.json"
        ])
    }

    func testSetupImporterRejectsInvalidData() {
        XCTAssertNil(CinemaSetupImporter.parse(data: Data("not a valid url or json".utf8)))
        XCTAssertNil(CinemaSetupImporter.parse(data: Data()))
    }

    func testBuildOptionsDeduplicatesAndNumbersArabicAndEnglishTracks() {
        let raw = [
            AddonSubtitle(id: "101", url: "https://example.org/en1.srt", lang: "en"),
            AddonSubtitle(id: "201", url: "https://example.org/ar1.srt", lang: "ar"),
            AddonSubtitle(id: "202", url: "https://example.org/ar1.srt", lang: "ara"),
            AddonSubtitle(id: "ar_web", url: "https://example.org/ar2.srt", lang: "arb"),
            AddonSubtitle(id: "301", url: "https://example.org/fr1.srt", lang: "fr"),
            AddonSubtitle(id: "302", url: "https://example.org/es1.srt", lang: "es"),
            AddonSubtitle(id: "303", url: "https://example.org/hi1.srt", lang: "hi")
        ]
        let options = AddonSubtitle.buildOptions(from: raw)
        XCTAssertEqual(options.count, 3)
        XCTAssertTrue(options[0].isArabic)
        XCTAssertTrue(options[0].label.hasPrefix("العربية #1"))
        XCTAssertTrue(options[1].isArabic)
        XCTAssertTrue(options[1].label.hasPrefix("العربية #2"))
        XCTAssertEqual(options[2].label, "English #1")
    }

    func testHardsubDetectionForArabicProviders() throws {
        let hardsubJSON = """
        {"name":"AKO 720p","url":"https://ako.example.org/arabseed/video.mp4"}
        """
        let softsubJSON = """
        {"name":"HdHub 720p Softsub","url":"https://hdhub.example.org/movie.mkv"}
        """
        let cleanJSON = """
        {"name":"1080p BluRay","url":"https://cdn.example.org/movie.mp4"}
        """
        let hardsub = try JSONDecoder().decode(AddonStream.self, from: Data(hardsubJSON.utf8))
        let softsub = try JSONDecoder().decode(AddonStream.self, from: Data(softsubJSON.utf8))
        let clean = try JSONDecoder().decode(AddonStream.self, from: Data(cleanJSON.utf8))

        XCTAssertTrue(hardsub.likelyHasBurnedArabicSubtitles(addonName: "AKO Arabic Sources"))
        XCTAssertFalse(softsub.likelyHasBurnedArabicSubtitles(addonName: "HdHub"))
        XCTAssertFalse(clean.likelyHasBurnedArabicSubtitles(addonName: "Sonix"))
    }

    func testQualityModeSortingMatchesPreference() throws {
        let s480 = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"480p","url":"https://example.org/480.mp4"}"#.utf8))
        let s720Clean = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"720p","url":"https://example.org/720.mp4"}"#.utf8))
        let s720Hardsub = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"720p","url":"https://arabseed.example.org/720.mp4"}"#.utf8))
        let s1080Clean = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"1080p","url":"https://example.org/1080.mp4"}"#.utf8))

        XCTAssertLessThan(
            s720Clean.qualitySortScore(mode: .balanced, addonName: "Sonix"),
            s480.qualitySortScore(mode: .balanced, addonName: "AKO")
        )
        XCTAssertLessThan(
            s720Clean.qualitySortScore(mode: .balanced, addonName: "Sonix"),
            s720Hardsub.qualitySortScore(mode: .balanced, addonName: "AKO")
        )
        XCTAssertLessThan(
            s1080Clean.qualitySortScore(mode: .high, addonName: "Sonix"),
            s720Clean.qualitySortScore(mode: .high, addonName: "Sonix")
        )
        XCTAssertLessThan(
            s480.qualitySortScore(mode: .saver, addonName: "AKO"),
            s1080Clean.qualitySortScore(mode: .saver, addonName: "Sonix")
        )
    }

    func testAddonStreamCarriesSubtitleOptionsAndAutoDisabledFlag() throws {
        let url = try XCTUnwrap(URL(string: "https://example.org/movie.mp4"))
        let subURL = try XCTUnwrap(URL(string: "https://example.org/ar1.srt"))
        let opt = CinemaSubtitleOption(id: subURL.absoluteString, url: subURL, label: "العربية #1", isArabic: true)
        let item = try XCTUnwrap(LocalMediaItem.addonStream(
            url: url,
            title: "Movie",
            subtitle: nil,
            lowBandwidth: false,
            qualityMode: .balanced,
            availableSubtitles: [opt],
            autoSubtitlesDisabled: true
        ))
        XCTAssertEqual(item.qualityMode, CinemaQualityMode.balanced.rawValue)
        XCTAssertEqual(item.availableSubtitles, [opt])
        XCTAssertEqual(item.autoSubtitlesDisabled, true)
        XCTAssertEqual(item.lowBandwidth, false)
    }

    func testForeignStreamsAreFilteredWhileArabicAndEnglishRemain() throws {
        let spanish = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"Español 720p","url":"https://example.org/es.mp4"}"#.utf8))
        let hindi = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"Hindi 1080p","url":"https://example.org/hi.mp4"}"#.utf8))
        let french = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"VOSTFR 1080p","url":"https://example.org/fr.mp4"}"#.utf8))
        let english = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"English 1080p","url":"https://example.org/en.mp4"}"#.utf8))
        let arabic = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"عربي مترجم 720p","url":"https://example.org/ar.mp4"}"#.utf8))
        let multi = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"Multi Audio Hindi/English","url":"https://example.org/multi.mp4"}"#.utf8))

        XCTAssertTrue(spanish.isNonArabicOrEnglish)
        XCTAssertTrue(hindi.isNonArabicOrEnglish)
        XCTAssertTrue(french.isNonArabicOrEnglish)
        XCTAssertFalse(english.isNonArabicOrEnglish)
        XCTAssertFalse(arabic.isNonArabicOrEnglish)
        XCTAssertFalse(multi.isNonArabicOrEnglish)
    }

    func testDirectDownloadableSkipsHLSAndAllowsMP4AndMKV() throws {
        let hls = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"720p","url":"https://example.org/live.m3u8"}"#.utf8))
        let mp4 = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"720p","url":"https://example.org/ep1.mp4"}"#.utf8))
        let mkv = try JSONDecoder().decode(AddonStream.self, from: Data(#"{"name":"720p","url":"https://example.org/ep1.mkv"}"#.utf8))

        XCTAssertFalse(hls.isDirectDownloadable)
        XCTAssertTrue(mp4.isDirectDownloadable)
        XCTAssertTrue(mkv.isDirectDownloadable)
    }

    func testLiveTVCatalogFiltersSearchJunkAndForeignFolders() {
        XCTAssertTrue(AddonCatalog(type: "tv", id: "vavoo_search_ar", name: "🔎 Arabia").requiresSearchOnly)
        XCTAssertTrue(AddonCatalog(type: "tv", id: "custom", name: "Search TV", extra: [.init(name: "search", isRequired: true)]).requiresSearchOnly)
        XCTAssertFalse(AddonCatalog(type: "tv", id: "vavoo_tv_ar", name: "SONIX • Arabia").requiresSearchOnly)

        XCTAssertTrue(AddonCatalog(type: "tv", id: "vavoo_tv_es", name: "SONIX • Spain").isNonArabicOrEnglishOrJunk)
        XCTAssertTrue(AddonCatalog(type: "tv", id: "pp-live-category-xxx-vip-18", name: "XXX VIP 18 - TV").isNonArabicOrEnglishOrJunk)
        XCTAssertTrue(AddonCatalog(type: "tv", id: "sonix_premium_promo", name: "SONIX ADDONS • PREMIUM").isNonArabicOrEnglishOrJunk)
        XCTAssertFalse(AddonCatalog(type: "tv", id: "vavoo_tv_ar", name: "SONIX • Arabia").isNonArabicOrEnglishOrJunk)
        XCTAssertFalse(AddonCatalog(type: "tv", id: "vavoo_tv_uk", name: "SONIX • United Kingdom").isNonArabicOrEnglishOrJunk)
        XCTAssertFalse(AddonCatalog(type: "tv", id: "pp-live-category-arab-osn", name: "Arab OSN - TV").isNonArabicOrEnglishOrJunk)
    }
}
