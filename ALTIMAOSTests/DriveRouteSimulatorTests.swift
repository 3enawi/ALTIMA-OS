import XCTest
@testable import ALTIMAOS

final class DriveRouteSimulatorTests: XCTestCase {
    func testInitialCoordinateIsInSharjahAlKhan() {
        var sim = DriveRouteSimulator()
        let first = sim.advance(by: 0.2)
        XCTAssertTrue((25.30...25.36).contains(first.latitude), "Unexpected latitude: \(first.latitude)")
        XCTAssertTrue((55.34...55.41).contains(first.longitude), "Unexpected longitude: \(first.longitude)")
        XCTAssertTrue(first.speedMPS.isFinite && first.speedMPS > 0)
        XCTAssertTrue((0.0..<360.0).contains(first.courseDegrees))
    }

    func testAdvanceMovesSmoothlyWithHeadingVariation() {
        var sim = DriveRouteSimulator()
        let start = sim.advance(by: 0.2)
        var headings = Set<Int>()
        var last = start

        for _ in 0..<200 {
            last = sim.advance(by: 0.2)
            XCTAssertTrue(last.latitude.isFinite)
            XCTAssertTrue(last.longitude.isFinite)
            XCTAssertTrue(last.speedMPS > 1.0 && last.speedMPS < 35.0, "Speed out of bounds: \(last.speedMPS)")
            XCTAssertTrue((0.0..<360.0).contains(last.courseDegrees), "Heading out of bounds: \(last.courseDegrees)")
            headings.insert(Int((last.courseDegrees / 5.0).rounded()))
        }

        let movedDist = DriveRouteSimulator.haversineMeters(
            from: DriveWaypoint(latitude: start.latitude, longitude: start.longitude, targetSpeedKMH: 0),
            to: DriveWaypoint(latitude: last.latitude, longitude: last.longitude, targetSpeedKMH: 0)
        )
        XCTAssertGreaterThan(movedDist, 250.0, "Vehicle should move significantly over 40 seconds.")
        XCTAssertGreaterThanOrEqual(headings.count, 2, "Expected heading change across curved road segments.")
    }

    func testLongRunWrapsCleanlyWithoutNaN() {
        var sim = DriveRouteSimulator()
        for _ in 0..<1500 {
            let p = sim.advance(by: 0.2)
            XCTAssertTrue(p.latitude.isFinite && p.longitude.isFinite)
            XCTAssertTrue(p.speedMPS.isFinite && p.speedMPS > 0)
            XCTAssertTrue(p.courseDegrees.isFinite && (0.0..<360.0).contains(p.courseDegrees))
        }
    }
}
