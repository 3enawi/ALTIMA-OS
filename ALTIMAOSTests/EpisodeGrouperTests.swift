import XCTest
@testable import ALTIMAOS

final class EpisodeGrouperTests: XCTestCase {
    func testSeriesAndMovieGrouping() {
        let files = [
            "Breaking.Bad.S01E02.1080p.mp4",
            "Breaking.Bad.S01E01.1080p.mp4",
            "Interstellar.2014.mp4",
            "المسلسل الحلقة 3.mp4"
        ]
        let grouped = EpisodeGrouper.groupFilenames(files)
        XCTAssertEqual(grouped.movies, ["Interstellar.2014.mp4"])
        XCTAssertEqual(grouped.series["Breaking Bad"], [
            "Breaking.Bad.S01E01.1080p.mp4",
            "Breaking.Bad.S01E02.1080p.mp4"
        ])
        let arabicInfo = EpisodeGrouper.parse(filename: "المسلسل الحلقة 3.mp4")
        XCTAssertTrue(arabicInfo.isSeries)
        XCTAssertEqual(arabicInfo.episode, 3)
    }
}
