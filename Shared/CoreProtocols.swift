import CoreGraphics
import Foundation

@MainActor
public protocol ReceiverEngine {
    var receiverModeLabel: String { get }
    var connectionState: ConnectionState { get }
    func start()
    func stop()
}

@MainActor
public protocol DiscoveryService {
    func startBrowsing()
    func stopBrowsing()
}

@MainActor
public protocol BluetoothService {
    var stateDescription: String { get }
    var supportsClassicRFCOMM: Bool { get }
}

public protocol AuthenticationProvider {
    var isAvailableOnCurrentPlatform: Bool { get }
    var unavailabilityReason: String? { get }
}

@MainActor
public protocol SessionTransport {
    func send(_ message: AltimaLinkMessage)
    func disconnect()
}

public protocol VideoDecoder {
    var decodedFrameCount: Int { get }
    var droppedFrameCount: Int { get }
}

@MainActor
public protocol AudioRenderer {
    var currentRouteDescription: String { get }
}

public protocol InputForwarder {
    func forwardTouch(at point: CGPoint, remoteSize: CGSize, containerSize: CGSize) -> Bool
}

public protocol ConnectionManager {
    var stateMachine: ConnectionStateMachine { get }
}

public protocol MediaController {
    func togglePlayPause()
    func seek(by seconds: TimeInterval)
}

@MainActor
public protocol LocationProvider {
    var currentSpeedKMH: Double { get }
    var sourceLabel: String { get }
}

@MainActor
public protocol DiagnosticLoggerProtocol: AnyObject {
    func log(_ level: String, category: String, message: String)
    func exportRedactedReport() -> String
}
