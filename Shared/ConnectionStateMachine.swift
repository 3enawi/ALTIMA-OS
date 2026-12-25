import Foundation

public enum ConnectionState: String, CaseIterable, Codable, Equatable {
    case idle
    case initializing
    case checkingPermissions
    case discovering
    case awaitingPairing
    case pairing
    case authenticating
    case negotiating
    case connected
    case streaming
    case reconnecting
    case disconnecting
    case disconnected
    case failed
    case unsupported
}

public struct ConnectionTransition: Identifiable, Equatable, Codable {
    public let id: UUID
    public let timestamp: Date
    public let previousState: ConnectionState
    public let newState: ConnectionState
    public let reason: String
    public let errorCode: String?
    public let recoveryAction: String?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        previousState: ConnectionState,
        newState: ConnectionState,
        reason: String,
        errorCode: String? = nil,
        recoveryAction: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.previousState = previousState
        self.newState = newState
        self.reason = reason
        self.errorCode = errorCode
        self.recoveryAction = recoveryAction
    }
}

public struct RetryPolicy: Equatable {
    public let maxAttempts: Int
    public let baseDelaySeconds: TimeInterval
    public let maxDelaySeconds: TimeInterval

    public init(maxAttempts: Int = 5, baseDelaySeconds: TimeInterval = 1.0, maxDelaySeconds: TimeInterval = 30.0) {
        self.maxAttempts = max(1, maxAttempts)
        self.baseDelaySeconds = max(0.1, baseDelaySeconds)
        self.maxDelaySeconds = max(self.baseDelaySeconds, maxDelaySeconds)
    }

    public func delay(forAttempt attempt: Int) -> TimeInterval? {
        guard attempt >= 1, attempt <= maxAttempts else { return nil }
        let exp = pow(2.0, Double(attempt - 1))
        return min(maxDelaySeconds, baseDelaySeconds * exp)
    }
}

public struct ConnectionStateMachine {
    public private(set) var currentState: ConnectionState
    public private(set) var history: [ConnectionTransition] = []
    public let maxHistoryCount: Int

    public init(initialState: ConnectionState = .idle, maxHistoryCount: Int = 200) {
        self.currentState = initialState
        self.maxHistoryCount = max(10, maxHistoryCount)
    }

    public static func isValidTransition(from: ConnectionState, to: ConnectionState) -> Bool {
        if from == to { return false }
        if to == .failed || to == .unsupported || to == .disconnecting || to == .disconnected {
            return true
        }
        switch from {
        case .idle:
            return to == .initializing || to == .checkingPermissions || to == .discovering || to == .awaitingPairing || to == .pairing || to == .connected
        case .initializing:
            return to == .checkingPermissions || to == .discovering || to == .awaitingPairing || to == .pairing || to == .connected || to == .idle
        case .checkingPermissions:
            return to == .discovering || to == .awaitingPairing || to == .idle
        case .discovering:
            return to == .awaitingPairing || to == .pairing || to == .connected || to == .reconnecting || to == .idle
        case .awaitingPairing:
            return to == .pairing || to == .authenticating || to == .connected || to == .streaming || to == .discovering || to == .idle
        case .pairing:
            return to == .authenticating || to == .negotiating || to == .connected
        case .authenticating:
            return to == .negotiating || to == .connected
        case .negotiating:
            return to == .connected || to == .streaming
        case .connected:
            return to == .streaming || to == .reconnecting || to == .awaitingPairing
        case .streaming:
            return to == .connected || to == .reconnecting
        case .reconnecting:
            return to == .discovering || to == .pairing || to == .negotiating || to == .connected || to == .idle
        case .disconnecting:
            return to == .idle || to == .initializing
        case .disconnected:
            return to == .idle || to == .initializing || to == .discovering || to == .awaitingPairing || to == .pairing || to == .reconnecting
        case .failed:
            return to == .idle || to == .initializing || to == .discovering || to == .reconnecting
        case .unsupported:
            return to == .idle || to == .checkingPermissions
        }
    }

    @discardableResult
    public mutating func transition(
        to newState: ConnectionState,
        reason: String,
        errorCode: String? = nil,
        recoveryAction: String? = nil,
        timestamp: Date = Date()
    ) -> Bool {
        guard Self.isValidTransition(from: currentState, to: newState) else {
            return false
        }
        let record = ConnectionTransition(
            timestamp: timestamp,
            previousState: currentState,
            newState: newState,
            reason: reason,
            errorCode: errorCode,
            recoveryAction: recoveryAction
        )
        currentState = newState
        history.append(record)
        if history.count > maxHistoryCount {
            history.removeFirst(history.count - maxHistoryCount)
        }
        return true
    }

    public mutating func resetHistory() {
        history.removeAll(keepingCapacity: false)
    }
}
