import XCTest
@testable import ALTIMAOS

final class AltimaLinkProtocolTests: XCTestCase {
    func testRoundTripChunkedStream() throws {
        let msg1 = AltimaLinkMessage.hello(HelloPayload(deviceName: "iPhone Test", role: "iphone-companion"))
        let msg2 = AltimaLinkMessage.remoteCommand(CinemaRemoteCommand(kind: .seekDelta, numericValue: 15))
        let msg3 = AltimaLinkMessage.telemetry(
            TelemetryPayload(
                latitude: 25.2048,
                longitude: 55.2708,
                speedMPS: 22.0,
                courseDegrees: 90.0,
                altitudeMeters: 10.0,
                horizontalAccuracy: 5.0
            )
        )

        let msg4 = AltimaLinkMessage.heading(142.5)

        var stream = Data()
        stream.append(try AltimaLinkFraming.encode(msg1))
        stream.append(try AltimaLinkFraming.encode(msg2))
        stream.append(try AltimaLinkFraming.encode(msg3))
        stream.append(try AltimaLinkFraming.encode(msg4))

        var buffer = AltimaLinkFrameBuffer()
        var decoded: [AltimaLinkMessage] = []
        for idx in stride(from: 0, to: stream.count, by: 7) {
            let end = min(idx + 7, stream.count)
            buffer.append(stream[idx..<end])
            decoded.append(contentsOf: try buffer.drainMessages())
        }
        XCTAssertEqual(decoded.count, 4)
        XCTAssertEqual(decoded[0], msg1)
        XCTAssertEqual(decoded[1], msg2)
        XCTAssertEqual(decoded[3], msg4)
    }

    func testOversizedFrameThrows() {
        var fake = Data([0x02, 0x00, 0x00, 0x00]) // 33 MB header
        fake.append(contentsOf: [0x01, 0x02])
        var buffer = AltimaLinkFrameBuffer()
        buffer.append(fake)
        XCTAssertThrowsError(try buffer.drainMessages())
    }
}
