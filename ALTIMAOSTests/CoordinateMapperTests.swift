import CoreGraphics
import XCTest
@testable import ALTIMAOS

final class CoordinateMapperTests: XCTestCase {
    func testLetterboxed16By9Inside4By3() {
        let mapper = CoordinateMapper(
            containerSize: CGSize(width: 1080, height: 810),
            remoteSize: CGSize(width: 1920, height: 1080)
        )
        let rect = mapper.activeContentRect
        XCTAssertEqual(rect.width, 1080, accuracy: 0.5)
        XCTAssertEqual(rect.height, 607.5, accuracy: 0.5)
        XCTAssertEqual(rect.minY, 101.25, accuracy: 0.5)

        // Touch in top black bar should return nil
        XCTAssertNil(mapper.mapToRemote(CGPoint(x: 540, y: 20)))

        // Center touch maps to remote center
        let center = mapper.mapToRemote(CGPoint(x: 540, y: 405))
        XCTAssertNotNil(center)
        XCTAssertEqual(center!.x, 960, accuracy: 1.0)
        XCTAssertEqual(center!.y, 540, accuracy: 1.0)
    }
}
