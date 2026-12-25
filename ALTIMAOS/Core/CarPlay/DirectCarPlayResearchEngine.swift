import Foundation

public struct FeasibilityGate: Identifiable, Equatable {
    public let id: String // "A"..."J"
    public let title: String
    public let status: String // "PASS", "PENDING", "BLOCKED", "UNSUPPORTED"
    public let evidence: String
}

/// Honest receiver diagnostic module documenting stock iPadOS CarPlay limitations.
@MainActor
public final class DirectCarPlayResearchEngine: ObservableObject, ReceiverEngine, AuthenticationProvider {
    public let receiverModeLabel = "Direct Wireless CarPlay Receiver — Feasibility Probe Only"
    public let isAvailableOnCurrentPlatform = false
    public let unavailabilityReason: String? =
        "Stock iPadOS 26.x blocks Bluetooth Classic SDP/RFCOMM, iAP2 transport, and MFi/BAA entitlements required for genuine CarPlay."

    @Published public private(set) var connectionState: ConnectionState = .unsupported
    @Published public private(set) var gates: [FeasibilityGate] = []

    private let logger: DiagnosticLogger

    public init(logger: DiagnosticLogger) {
        self.logger = logger
        rebuildGates(networkPass: false, bonjourReady: false, btPoweredOn: false)
    }

    public func start() {
        connectionState = .unsupported
        logger.warn("CarPlayResearch", "Direct native CarPlay receiver cannot start on stock iPadOS: missing BT Classic/iAP2/MFi/BAA.")
    }

    public func stop() {
        connectionState = .unsupported
    }

    public func updateProbeResults(networkPass: Bool, bonjourReady: Bool, btPoweredOn: Bool) {
        rebuildGates(networkPass: networkPass, bonjourReady: bonjourReady, btPoweredOn: btPoweredOn)
    }

    private func rebuildGates(networkPass: Bool, bonjourReady: Bool, btPoweredOn: Bool) {
        gates = [
            FeasibilityGate(id: "A", title: "Native iPad app compiles", status: "PASS", evidence: "Running binary compiled via macOS CI"),
            FeasibilityGate(id: "B", title: "App installs & launches on iPad 8", status: "PASS", evidence: "App is executing on device"),
            FeasibilityGate(id: "C", title: "Local Network TCP listener", status: networkPass ? "PASS" : "PENDING", evidence: networkPass ? "TCP listener bound on LAN" : "Tap Run Capability Probe"),
            FeasibilityGate(id: "D", title: "Supported Bonjour discovery (_altimalink._tcp)", status: bonjourReady ? "PASS" : "PENDING", evidence: bonjourReady ? "NWBrowser/NWListener ready" : "Bluetooth BLE: \(btPoweredOn ? "On" : "Off/Pending")"),
            FeasibilityGate(id: "E", title: "iPhone CarPlay Settings detects iPad", status: "BLOCKED", evidence: "No public BT Classic SDP/RFCOMM or iAP2 API"),
            FeasibilityGate(id: "F", title: "Genuine CarPlay session established", status: "BLOCKED", evidence: "Requires MFi coprocessor or internal BAA entitlement"),
            FeasibilityGate(id: "G", title: "Real CarPlay video stream displayed", status: "BLOCKED", evidence: "Upstream Gate F blocked"),
            FeasibilityGate(id: "H", title: "Real CarPlay audio received", status: "BLOCKED", evidence: "Upstream Gate F blocked"),
            FeasibilityGate(id: "I", title: "CarPlay touch input forwarded", status: "BLOCKED", evidence: "Upstream Gate F blocked"),
            FeasibilityGate(id: "J", title: "CarPlay automatic reconnection", status: "BLOCKED", evidence: "Upstream Gate F blocked")
        ]
    }
}
