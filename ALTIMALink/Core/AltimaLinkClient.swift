import Foundation
import Network
import UIKit

public struct DiscoveredHeadUnit: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let endpoint: NWEndpoint
}

@MainActor
public final class AltimaLinkClient: ObservableObject {
    @Published public private(set) var discoveredHeadUnits: [DiscoveredHeadUnit] = []
    @Published public private(set) var stateMachine = ConnectionStateMachine()
    @Published public private(set) var connectedHostName: String?
    @Published public private(set) var lastStatus: PlaybackStatusPayload?
    @Published public private(set) var logs: [String] = []

    private var browser: NWBrowser?
    private var connection: NWConnection?
    private var heartbeatTimer: Timer?
    private var frameBuffer = AltimaLinkFrameBuffer()
    private let queue = DispatchQueue(label: "com.altimaos.link-client")

    public init() {}

    public func startDiscovery() {
        stopDiscovery()
        stateMachine.transition(to: .discovering, reason: "Browsing \(AltimaLinkConstants.serviceType)")
        let descriptor = NWBrowser.Descriptor.bonjour(type: AltimaLinkConstants.serviceType, domain: nil)
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let newBrowser = NWBrowser(for: descriptor, using: parameters)

        newBrowser.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.discoveredHeadUnits = results.map { result in
                    let label = "\(result.endpoint)"
                    return DiscoveredHeadUnit(id: label, name: label, endpoint: result.endpoint)
                }
            }
        }
        newBrowser.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                if case let .failed(err) = state {
                    self?.appendLog("Browse failed: \(err.localizedDescription)")
                }
            }
        }
        newBrowser.start(queue: queue)
        browser = newBrowser
        appendLog("Started Bonjour discovery for \(AltimaLinkConstants.serviceType)")
    }

    public func stopDiscovery() {
        browser?.cancel()
        browser = nil
    }

    public func connect(to headUnit: DiscoveredHeadUnit) {
        openConnection(NWConnection(to: headUnit.endpoint, using: tcpParameters()), label: headUnit.name)
    }

    public func connectManually(host: String, port: UInt16 = AltimaLinkConstants.defaultPort) {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let nwPort = NWEndpoint.Port(rawValue: port) else {
            appendLog("Invalid manual host or port.")
            return
        }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(trimmed), port: nwPort)
        openConnection(NWConnection(to: endpoint, using: tcpParameters()), label: "\(trimmed):\(port)")
    }

    private func tcpParameters() -> NWParameters {
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        return params
    }

    private func openConnection(_ newConnection: NWConnection, label: String) {
        disconnect()
        connection = newConnection
        frameBuffer.reset()
        stateMachine.transition(to: .pairing, reason: "Connecting to \(label)")
        appendLog("Connecting to \(label)...")

        newConnection.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch state {
                case .ready:
                    self.stateMachine.transition(to: .connected, reason: "Connected to \(label)")
                    self.connectedHostName = label
                    self.send(.hello(HelloPayload(deviceName: UIDevice.current.name, role: "iphone-companion")))
                    self.startHeartbeat()
                    self.appendLog("Connected to \(label)")
                    self.receiveLoop(on: newConnection)
                case let .failed(error):
                    self.stateMachine.transition(to: .failed, reason: error.localizedDescription)
                    self.appendLog("Connection failed: \(error.localizedDescription)")
                    self.connectedHostName = nil
                case .cancelled:
                    self.connectedHostName = nil
                default:
                    break
                }
            }
        }
        newConnection.start(queue: queue)
    }

    public func disconnect() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        connection?.cancel()
        connection = nil
        connectedHostName = nil
        frameBuffer.reset()
        stateMachine.transition(to: .disconnected, reason: "Disconnected")
    }

    private func startHeartbeat() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.connection != nil else { return }
                self.send(.ping(Date()))
            }
        }
    }

    public func send(_ message: AltimaLinkMessage) {
        guard let connection else { return }
        do {
            let data = try AltimaLinkFraming.encode(message)
            connection.send(content: data, completion: .contentProcessed { [weak self] error in
                if let error {
                    Task { @MainActor [weak self] in
                        self?.appendLog("Send error: \(error.localizedDescription)")
                    }
                }
            })
        } catch {
            appendLog("Encode error: \(error.localizedDescription)")
        }
    }

    private func receiveLoop(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] content, _, isComplete, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let data = content, !data.isEmpty {
                    self.frameBuffer.append(data)
                    do {
                        for msg in try self.frameBuffer.drainMessages() {
                            self.handle(msg)
                        }
                    } catch {
                        self.appendLog("Framing error: \(error.localizedDescription)")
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
        switch message {
        case let .hello(payload):
            connectedHostName = payload.deviceName
            appendLog("Paired with \(payload.deviceName)")
        case let .playbackStatus(status):
            lastStatus = status
        case let .ping(ts):
            send(.pong(ts))
        default:
            break
        }
    }

    public func appendLog(_ text: String) {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        logs.insert("[\(df.string(from: Date()))] \(text)", at: 0)
        if logs.count > 120 { logs.removeLast() }
    }
}
