import XCTest
@testable import ALTIMAOS

final class LogRedactorTests: XCTestCase {
    func testRedactsSecretsEmailsAndOptionalIPv4() {
        let raw = "Bearer abc.def.ghi email=test@example.com password=supersecret ip=192.168.1.44"
        let redacted = LogRedactor.redact(raw, maskIPv4: true)
        XCTAssertFalse(redacted.contains("abc.def.ghi"))
        XCTAssertFalse(redacted.contains("test@example.com"))
        XCTAssertFalse(redacted.contains("supersecret"))
        XCTAssertFalse(redacted.contains("192.168.1.44"))
        XCTAssertTrue(redacted.contains("[REDACTED_IP]"))
    }
}
