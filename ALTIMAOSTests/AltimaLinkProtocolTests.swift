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
                horizontalAccuracy: 5.0,
                timestamp: Date(timeIntervalSince1970: 1_766_884_824)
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
        XCTAssertEqual(decoded[2], msg3)
        XCTAssertEqual(decoded[3], msg4)
    }

    func testSimulatedFixCarriesSourceAcrossLink() throws {
        var simulator = DriveRouteSimulator()
        let fix = simulator.advance(by: 0.2)
        var buffer = AltimaLinkFrameBuffer()
        buffer.append(try AltimaLinkFraming.encode(.telemetry(fix)))
        let decoded = try buffer.drainMessages()
        guard case let .telemetry(received)? = decoded.first else {
            return XCTFail("Expected companion telemetry")
        }
        XCTAssertEqual(received.isSimulated, true)
    }

    func testGoogleDirectionsHandoffUsesDestinationAndNoKey() throws {
        let place = DestinationPayload(name: "Corniche", address: "", latitude: 25.33, longitude: 55.38)
        let url = try XCTUnwrap(place.googleDirectionsURL)
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.host, "www.google.com")
        XCTAssertEqual(components.queryItems?.first(where: { $0.name == "destination" })?.value, "25.33,55.38")
        XCTAssertNil(components.queryItems?.first(where: { $0.name == "key" }))
        XCTAssertNil(DestinationPayload(name: "", address: "", latitude: 120, longitude: 0).googleDirectionsURL)
    }

    func testParkingDirectionsRequestWalkingNavigationWithoutGoogleKey() throws {
        let spot = DestinationPayload(name: "Parking", address: "", latitude: 25.33, longitude: 55.38,
                                      source: DestinationPayload.parkingSource)
        let url = try XCTUnwrap(spot.googleDirectionsURL(startNavigation: true, walking: true))
        let query = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(query.first { $0.name == "travelmode" }?.value, "walking")
        XCTAssertEqual(query.first { $0.name == "dir_action" }?.value, "navigate")
        XCTAssertNil(query.first { $0.name == "origin" })
    }

    func testRemoteAbsoluteSeekRoundTrip() throws {
        let message = AltimaLinkMessage.remoteCommand(CinemaRemoteCommand(kind: .seekAbsolute, numericValue: 125))
        var buffer = AltimaLinkFrameBuffer()
        buffer.append(try AltimaLinkFraming.encode(message))
        XCTAssertEqual(try buffer.drainMessages(), [message])
    }

    func testOversizedFrameThrows() {
        var fake = Data([0x02, 0x00, 0x00, 0x00]) // 33 MB header
        fake.append(contentsOf: [0x01, 0x02])
        var buffer = AltimaLinkFrameBuffer()
        buffer.append(fake)
        XCTAssertThrowsError(try buffer.drainMessages())
    }
}
