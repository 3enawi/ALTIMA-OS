import Foundation
import Network
import UIKit

/// Triple-layer receiver for ALTIMA OS (iPad):
///   Layer 1: MultipeerConnectivity P2P (BT + AWDL Wi-Fi — works on 4G/5G Hotspot & offline)
///   Layer 2: Direct Hotspot Gateway TCP dial (172.20.10.1:47822 when iPad joins iPhone Hotspot)
///   Layer 3: Bonjour (_altimalink._tcp) TCP listener on port 47821
@MainActor
public final class AltimaLinkServer: ObservableObject, SessionTransport {
    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var listeningPort: UInt16 = AltimaLinkConstants.defaultPort
    @Published public private(set) var connectedPeerName: String?
    @Published public private(set) var activeTransportLabel: String = "Searching..."
    @Published public private(set) var stateMachine = ConnectionStateMachine()
    @Published public private(set) var lastMessageSummary: String = "Waiting for iPhone"
    @Published public private(set) var receivedPacketCount: Int = 0
    @Published public private(set) var multipeerStatus: String = "Idle"

    public var onTelemetry: ((TelemetryPayload) -> Void)?
    public var onHeading: ((Double) -> Void)?
    public var onDestination: ((DestinationPayload) -> Void)?
    public var onCastURL: ((CastURLPayload) -> Void)?
    public var onRemoteCommand: ((CinemaRemoteCommand) -> Void)?

    public let multipeer = MultipeerLinkTransport(role: .advertiser)

    private var listener: NWListener?
    private var tcpConnection: NWConnection?
    private var hotspotDialConnection: NWConnection?
    private var hotspotRetryTimer: Timer?
    private var frameBuffer = AltimaLinkFrameBuffer()
    private var hotspotFrameBuffer = AltimaLinkFrameBuffer()
    private let queue = DispatchQueue(label: "com.altimaos.altimalink-server")
    private let logger: DiagnosticLogger

    public init(logger: DiagnosticLogger) {
        self.logger = logger
        wireMultipeer()
    }

    private func wireMultipeer() {
        multipeer.onPeerConnected = { [weak self] peerName in
            guard let self else { return }
            self.connectedPeerName = peerName
            self.activeTransportLabel = "Multipeer P2P"
            self.multipeerStatus = self.multipeer.statusText
            self.stateMachine.transition(to: .connected, reason: "Multipeer P2P connected: \(peerName)")
            self.multipeer.send(.hello(HelloPayload(deviceName: UIDevice.current.name, role: "ipad-headunit")), reliable: true)
            self.logger.info("AltimaLink", "Multipeer P2P connected to \(peerName)")
        }
        multipeer.onPeerDisconnected = { [weak self] in
            guard let self else { return }
            self.multipeerStatus = self.multipeer.statusText
            if self.tcpConnection == nil && self.hotspotDialConnection == nil {
                self.connectedPeerName = nil
                self.activeTransportLabel = "Searching..."
                self.stateMachine.transition(to: .awaitingPairing, reason: "Multipeer P2P peer left")
            }
        }
        multipeer.onMessage = { [weak self] message in
            self?.handle(message, transport: "Multipeer P2P")
        }
    }

    public func ensureRunning() {
        if !multipeer.isRunning {
            multipeer.start()
            multipeerStatus = multipeer.statusText
        } else {
            multipeer.restartDiscoveryIfNeeded()
        }
        if !isRunning {
            logger.info("AltimaLink", "Recovering TCP listener after background suspension.")
            listener?.cancel()
            listener = nil
            startTCPListener()
        }
    }

    public func start() {
        stateMachine.transition(to: .initializing, reason: "Starting Triple-Layer ALTIMA Link")
        multipeer.start()
        multipeerStatus = multipeer.statusText
        startTCPListener()
    }

    public func stop() {
        hotspotRetryTimer?.invalidate()
        hotspotRetryTimer = nil
        disconnect()
        multipeer.stop()
        multipeerStatus = "Stopped"
        listener?.cancel()
        listener = nil
        isRunning = false
        activeTransportLabel = "Stopped"
        stateMachine.transition(to: .idle, reason: "Server stopped by user")
    }

    public func disconnect() {
        tcpConnection?.cancel()
        tcpConnection = nil
        hotspotDialConnection?.cancel()
        hotspotDialConnection = nil
        frameBuffer.reset()
        hotspotFrameBuffer.reset()
        if !multipeer.isConnected {
            connectedPeerName = nil
            activeTransportLabel = "Searching..."
            if isRunning {
                stateMachine.transition(to: .awaitingPairing, reason: "Waiting for companion link")
            }
        }
    }

    /// Automatically dials iPhone Personal Hotspot gateway (172.20.10.1:47822) when iPad joins Hotspot.
    public func connectToHotspotHostIfNeeded(localIPv4: String?) {
        guard let ip = localIPv4, ip.hasPrefix("172.20.10.") else {
            hotspotRetryTimer?.invalidate()
            hotspotRetryTimer = nil
            return
        }
        guard !multipeer.isConnected, tcpConnection == nil, hotspotDialConnection == nil else {
            return
        }
        dialHotspotGateway()
        if hotspotRetryTimer == nil {
            hotspotRetryTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if self.multipeer.isConnected || self.tcpConnection != nil || self.hotspotDialConnection != nil {
                        return
                    }
                    self.dialHotspotGateway()
                }
            }
        }
    }

    private func dialHotspotGateway() {
        guard let port = NWEndpoint.Port(rawValue: AltimaLinkConstants.hotspotDirectPort) else { return }
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(AltimaLinkConstants.hotspotGatewayIP), port: port)
        let conn = NWConnection(to: endpoint, using: params)
        hotspotDialConnection = conn
        hotspotFrameBuffer.reset()
        conn.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch state {
                case .ready:
                    self.activeTransportLabel = "Hotspot Direct"
                    self.connectedPeerName = "iPhone (Hotspot)"
                    self.stateMachine.transition(to: .connected, reason: "Connected directly to 172.20.10.1:\(AltimaLinkConstants.hotspotDirectPort)")
                    self.send(.hello(HelloPayload(deviceName: UIDevice.current.name, role: "ipad-headunit")))
                    self.logger.info("AltimaLink", "Hotspot Direct connected to 172.20.10.1.")
                    self.receiveLoop(on: conn, isHotspot: true)
                case .failed, .cancelled:
                    self.hotspotDialConnection = nil
                    if !self.multipeer.isConnected && self.tcpConnection == nil {
                        self.connectedPeerName = nil
                        self.activeTransportLabel = "Searching..."
                    }
                default:
                    break
                }
            }
        }
        conn.start(queue: queue)
    }

    private func startTCPListener() {
        guard !isRunning else { return }
        do {
            let parameters = NWParameters.tcp
            parameters.includePeerToPeer = true
            let port = NWEndpoint.Port(rawValue: AltimaLinkConstants.defaultPort) ?? .any
            let newListener = try NWListener(using: parameters, on: port)
            let deviceName = UIDevice.current.name
            newListener.service = NWListener.Service(name: "ALTIMA OS — \(deviceName)", type: AltimaLinkConstants.serviceType)

            newListener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.listeningPort = newListener.port?.rawValue ?? AltimaLinkConstants.defaultPort
                        if self.connectedPeerName == nil {
                            self.stateMachine.transition(
                                to: .awaitingPairing,
                                reason: "Advertising P2P + \(AltimaLinkConstants.serviceType):\(self.listeningPort)"
                            )
                        }
                        self.logger.info("AltimaLink", "Listening on port \(self.listeningPort) + Multipeer P2P.")
                    case let .failed(error):
                        self.isRunning = false
                        self.logger.error("AltimaLink", "LAN listener failed: \(error.localizedDescription)")
                    case .cancelled:
                        self.isRunning = false
                    default:
                        break
                    }
                }
            }

            newListener.newConnectionHandler = { [weak self] connection in
                Task { @MainActor [weak self] in
                    self?.acceptTCPConnection(connection)
                }
            }

            newListener.start(queue: queue)
            listener = newListener
        } catch {
            logger.error("AltimaLink", "Failed to create TCP listener: \(error.localizedDescription)")
        }
    }

    public func send(_ message: AltimaLinkMessage) {
        let reliable: Bool
        switch message {
        case .telemetry, .heading: reliable = false
        default: reliable = true
        }
        if multipeer.isConnected {
            multipeer.send(message, reliable: reliable)
            return
        }
        let target = hotspotDialConnection ?? tcpConnection
        guard let connection = target else { return }
        do {
            let data = try AltimaLinkFraming.encode(message)
            connection.send(content: data, completion: .contentProcessed { [weak self] error in
                if let error {
                    Task { @MainActor [weak self] in
                        self?.logger.warn("AltimaLink", "Send error: \(error.localizedDescription)")
                    }
                }
            })
        } catch {
            logger.error("AltimaLink", "Encode error: \(error.localizedDescription)")
        }
    }

    private func acceptTCPConnection(_ connection: NWConnection) {
        tcpConnection?.cancel()
        tcpConnection = connection
        frameBuffer.reset()
        connection.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch state {
                case .ready:
                    if !self.multipeer.isConnected {
                        self.activeTransportLabel = "LAN TCP"
                        self.stateMachine.transition(to: .connected, reason: "LAN TCP connected")
                    }
                    self.send(.hello(HelloPayload(deviceName: UIDevice.current.name, role: "ipad-headunit")))
                    self.logger.info("AltimaLink", "iPhone companion connected via LAN TCP.")
                    self.receiveLoop(on: connection, isHotspot: false)
                case .failed, .cancelled:
                    self.tcpConnection = nil
                    if !self.multipeer.isConnected && self.hotspotDialConnection == nil {
                        self.connectedPeerName = nil
                        self.activeTransportLabel = "Searching..."
                    }
                default:
                    break
                }
            }
        }
        connection.start(queue: queue)
    }

    private func receiveLoop(on connection: NWConnection, isHotspot: Bool) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] content, _, isComplete, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let data = content, !data.isEmpty {
                    do {
                        let messages: [AltimaLinkMessage]
                        if isHotspot {
                            self.hotspotFrameBuffer.append(data)
                            messages = try self.hotspotFrameBuffer.drainMessages()
                        } else {
                            self.frameBuffer.append(data)
                            messages = try self.frameBuffer.drainMessages()
                        }
                        let transport = isHotspot ? "Hotspot Direct" : "LAN TCP"
                        for message in messages {
                            self.handle(message, transport: transport)
                        }
                    } catch {
                        self.logger.error("AltimaLink", "Framing error: \(error.localizedDescription)")
                        connection.cancel()
                        return
                    }
                }
                if isComplete || error != nil {
                    connection.cancel()
                    return
                }
                self.receiveLoop(on: connection, isHotspot: isHotspot)
            }
        }
    }

    private func handle(_ message: AltimaLinkMessage, transport: String) {
        receivedPacketCount += 1
        activeTransportLabel = transport
        switch message {
        case let .hello(payload):
            connectedPeerName = payload.deviceName
            lastMessageSummary = "\(transport): \(payload.deviceName)"
            logger.info("AltimaLink", "Hello from \(payload.deviceName) via \(transport)")
        case let .ping(ts):
            send(.pong(ts))
        case .pong:
            break
        case let .telemetry(payload):
            if stateMachine.currentState != .streaming {
                stateMachine.transition(to: .streaming, reason: "Live GPS via \(transport)")
            }
            let speedKMH = max(0, payload.speedMPS * 3.6)
            lastMessageSummary = String(format: "GPS %.0f km/h", speedKMH)
            if receivedPacketCount == 1 || receivedPacketCount % 10 == 0 {
                logger.info("AltimaLink", "Telemetry milestone: \(receivedPacketCount) packets, speed=\(String(format: "%.1f", speedKMH)) km/h via \(transport)")
            }
            onTelemetry?(payload)
        case let .heading(deg):
            onHeading?(deg)
        case let .destination(payload):
            lastMessageSummary = "Destination: \(payload.name)"
            logger.info("AltimaLink", "Received destination: \(payload.name)")
            onDestination?(payload)
        case let .castURL(payload):
            lastMessageSummary = "Cast: \(payload.title)"
            logger.info("AltimaLink", "Received cast URL: \(payload.platform)")
            onCastURL?(payload)
        case let .remoteCommand(cmd):
            lastMessageSummary = "Remote: \(cmd.kind.rawValue)"
            onRemoteCommand?(cmd)
        case .playbackStatus:
            break
        }
    }
}
