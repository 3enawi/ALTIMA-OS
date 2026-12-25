import XCTest
@testable import ALTIMAOS

final class SRTSubtitleParserTests: XCTestCase {
    func testParsesArabicUTF8AndLookupWithOffset() {
        let sample = """
        1
        00:00:01,000 --> 00:00:04,000
        مرحباً بك في ألتما أو إس

        2
        00:00:05,500 --> 00:00:09,000
        <i>وضع السينما الليلي</i>
        """
        let cues = SRTSubtitleParser.parse(string: sample)
        XCTAssertEqual(cues.count, 2)
        XCTAssertEqual(cues[0].text, "مرحباً بك في ألتما أو إس")
        XCTAssertEqual(cues[1].text, "وضع السينما الليلي")

        XCTAssertEqual(SRTSubtitleParser.cue(in: cues, at: 2.0)?.id, 1)
        XCTAssertNil(SRTSubtitleParser.cue(in: cues, at: 4.5))
        // With +1.0s sync offset, 4.5s displays cue 1 (3.5s)
        XCTAssertEqual(SRTSubtitleParser.cue(in: cues, at: 4.5, offset: 1.0)?.id, 1)
    }

    func testParsesWebVTT() {
        let vtt = """
        WEBVTT

        00:01.000 --> 00:03.500
        Hello Altima
        """
        let cues = SRTSubtitleParser.parse(string: vtt)
        XCTAssertEqual(cues.count, 1)
        XCTAssertEqual(cues[0].text, "Hello Altima")
    }
}
