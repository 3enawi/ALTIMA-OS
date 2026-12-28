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

    func testParsesWhitespaceBlankLinesAndStripsASSTags() {
        let srt = "1\n00:00:01,000 --> 00:00:03,000\n{\\an8}السطر الأول\n   \n2\n00:00:04,000 --> 00:00:06,000\n{\\i1}السطر الثاني{\\i0}"
        let cues = SRTSubtitleParser.parse(string: srt)
        XCTAssertEqual(cues.count, 2)
        XCTAssertEqual(cues[0].text, "السطر الأول")
        XCTAssertEqual(cues[1].text, "السطر الثاني")
    }

    func testEncodeSRTRoundTripsArabicCues() {
        let original = [
            SubtitleCue(id: 1, startTime: 1.25, endTime: 4.5, text: "مرحباً بالحلقة الأولى"),
            SubtitleCue(id: 2, startTime: 3661.0, endTime: 3665.75, text: "نهاية الحلقة")
        ]
        let encoded = SRTSubtitleParser.encodeSRT(cues: original)
        let parsed = SRTSubtitleParser.parse(data: encoded)
        XCTAssertEqual(parsed.count, 2)
        XCTAssertEqual(parsed[0].text, "مرحباً بالحلقة الأولى")
        XCTAssertEqual(parsed[0].startTime, 1.25, accuracy: 0.01)
        XCTAssertEqual(parsed[1].startTime, 3661.0, accuracy: 0.01)
        XCTAssertEqual(parsed[1].endTime, 3665.75, accuracy: 0.01)
    }
}
