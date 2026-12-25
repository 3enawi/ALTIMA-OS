import Foundation
import Network
import UIKit

@MainActor
public final class AltimaLinkServer: ObservableObject, SessionTransport {
    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var listeningPort: UInt16 = AltimaLinkConstants.defaultPort
    @Published public private(set) var connectedPeerName: String?
    @Published public private(set) var stateMachine = ConnectionStateMachine()
    @Published public private(set) var lastMessageSummary: String = "None"
    @Published public private(set) var receivedPacketCount: Int = 0

    public var onTelemetry: ((TelemetryPayload) -> Void)?
    public var onDestination: ((DestinationPayload) -> Void)?
    public var onCastURL: ((CastURLPayload) -> Void)?
    public var onRemoteCommand: ((CinemaRemoteCommand) -> Void)?

    private var listener: NWListener?
    private var activeConnection: NWConnection?
    private var frameBuffer = AltimaLinkFrameBuffer()
    private let queue = DispatchQueue(label: "com.altimaos.altimalink-server")
    private let logger: DiagnosticLogger

    public init(logger: DiagnosticLogger) {
        self.logger = logger
    }

    public func ensureRunning() {
        if !isRunning {
            logger.info("AltimaLink", "Recovering listener after background suspension.")
            listener?.cancel()
            listener = nil
            start()
        }
    }

    public func start() {
        guard !isRunning else { return }
        stateMachine.transition(to: .initializing, reason: "Starting ALTIMA Link TCP/Bonjour listener")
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
                        self.stateMachine.transition(
                            to: .awaitingPairing,
                            reason: "Advertising \(AltimaLinkConstants.serviceType) on port \(self.listeningPort)"
                        )
                        self.logger.info("AltimaLink", "Listening on port \(self.listeningPort) (\(AltimaLinkConstants.serviceType))")
                    case let .failed(error):
                        self.isRunning = false
                        self.stateMachine.transition(
                            to: .failed,
                            reason: "Listener failed: \(error.localizedDescription)",
                            errorCode: "NW_LISTENER_FAIL",
                            recoveryAction: "Grant Local Network permission and retry."
                        )
                        self.logger.error("AltimaLink", "Listener failed: \(error.localizedDescription)")
                    case .cancelled:
                        self.isRunning = false
                        self.stateMachine.transition(to: .idle, reason: "Listener stopped")
                    default:
                        break
                    }
                }
            }

            newListener.newConnectionHandler = { [weak self] connection in
                Task { @MainActor [weak self] in
                    self?.acceptConnection(connection)
                }
            }

            newListener.start(queue: queue)
            listener = newListener
        } catch {
            stateMachine.transition(
                to: .failed,
                reason: error.localizedDescription,
                errorCode: "NW_LISTENER_INIT",
                recoveryAction: "Check port availability and restart server."
            )
            logger.error("AltimaLink", "Failed to create listener: \(error.localizedDescription)")
        }
    }

    public func stop() {
        disconnect()
        listener?.cancel()
        listener = nil
        isRunning = false
        stateMachine.transition(to: .idle, reason: "Server stopped by user")
    }

    public func disconnect() {
        activeConnection?.cancel()
        activeConnection = nil
        connectedPeerName = nil
        frameBuffer.reset()
        if isRunning {
            stateMachine.transition(to: .awaitingPairing, reason: "Peer disconnected; waiting for new link")
        }
    }

    public func send(_ message: AltimaLinkMessage) {
        guard let connection = activeConnection else { return }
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

    private func acceptConnection(_ connection: NWConnection) {
        activeConnection?.cancel()
        activeConnection = connection
        frameBuffer.reset()
        stateMachine.transition(to: .pairing, reason: "Incoming TCP peer accepted")

        connection.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch state {
                case .ready:
                    self.stateMachine.transition(to: .connected, reason: "ALTIMA Link TCP ready")
                    self.send(.hello(HelloPayload(deviceName: UIDevice.current.name, role: "ipad-headunit")))
                    self.logger.info("AltimaLink", "iPhone companion connected.")
                    self.receiveLoop(on: connection)
                case let .failed(error):
                    self.logger.warn("AltimaLink", "Peer connection failed: \(error.localizedDescription)")
                    self.disconnect()
                case .cancelled:
                    self.disconnect()
                default:
                    break
                }
            }
        }
        connection.start(queue: queue)
    }

    private func receiveLoop(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] content, _, isComplete, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let data = content, !data.isEmpty {
                    self.frameBuffer.append(data)
                    do {
                        let messages = try self.frameBuffer.drainMessages()
                        for message in messages {
                            self.handle(message)
                        }
                    } catch {
                        self.logger.error("AltimaLink", "Framing error: \(error.localizedDescription)")
                        self.disconnect()
                        return
                    }
                }
                if isComplete || error != nil {
                    self.disconnect()
                    return
                }
                self.receiveLoop(on: connection)
            }
        }
    }

    private func handle(_ message: AltimaLinkMessage) {
        receivedPacketCount += 1
        switch message {
        case let .hello(payload):
            connectedPeerName = payload.deviceName
            lastMessageSummary = "Connected: \(payload.deviceName)"
            logger.info("AltimaLink", "Hello from \(payload.deviceName) v\(payload.appVersion)")
        case let .ping(ts):
            send(.pong(ts))
        case .pong:
            break
        case let .telemetry(payload):
            if stateMachine.currentState != .streaming {
                stateMachine.transition(to: .streaming, reason: "Receiving live GPS telemetry from iPhone")
            }
            lastMessageSummary = String(format: "GPS %.1f km/h", max(0, payload.speedMPS * 3.6))
            onTelemetry?(payload)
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
