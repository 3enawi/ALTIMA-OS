import XCTest
@testable import ALTIMAOS

final class ConnectionStateMachineTests: XCTestCase {
    func testValidHappyPathTransitions() {
        var sm = ConnectionStateMachine()
        XCTAssertEqual(sm.currentState, .idle)
        XCTAssertTrue(sm.transition(to: .initializing, reason: "Start"))
        XCTAssertTrue(sm.transition(to: .awaitingPairing, reason: "Listening"))
        XCTAssertTrue(sm.transition(to: .pairing, reason: "Incoming peer"))
        XCTAssertTrue(sm.transition(to: .connected, reason: "Ready"))
        XCTAssertTrue(sm.transition(to: .streaming, reason: "Telemetry active"))
        XCTAssertEqual(sm.history.count, 5)
    }

    func testInvalidTransitionRejected() {
        var sm = ConnectionStateMachine()
        XCTAssertFalse(sm.transition(to: .streaming, reason: "Cannot jump straight from idle"))
        XCTAssertEqual(sm.currentState, .idle)
        XCTAssertTrue(sm.history.isEmpty)
    }

    func testRetryPolicyExponentialBackoff() {
        let policy = RetryPolicy(maxAttempts: 4, baseDelaySeconds: 1.0, maxDelaySeconds: 5.0)
        XCTAssertEqual(policy.delay(forAttempt: 1), 1.0)
        XCTAssertEqual(policy.delay(forAttempt: 2), 2.0)
        XCTAssertEqual(policy.delay(forAttempt: 3), 4.0)
        XCTAssertEqual(policy.delay(forAttempt: 4), 5.0)
        XCTAssertNil(policy.delay(forAttempt: 5))
    }
}
