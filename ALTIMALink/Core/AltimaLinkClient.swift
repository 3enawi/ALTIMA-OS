import Foundation
import Network
import UIKit

public struct DiscoveredHeadUnit: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let endpoint: NWEndpoint
}

/// Triple-layer sender for ALTIMA Link (iPhone):
///   Layer 1: MultipeerConnectivity P2P (BT + AWDL — works on 4G/5G Hotspot & offline)
///   Layer 2: Direct Hotspot Host Listener on port 47822 (accepts iPad at 172.20.10.2 -> 172.20.10.1:47822)
///   Layer 3: Bonjour (_altimalink._tcp) browser & manual IP
@MainActor
public final class AltimaLinkClient: ObservableObject {
    @Published public private(set) var discoveredHeadUnits: [DiscoveredHeadUnit] = []
    @Published public private(set) var stateMachine = ConnectionStateMachine()
    @Published public private(set) var connectedHostName: String?
    @Published public private(set) var activeTransportLabel: String = "Searching..."
    @Published public private(set) var incomingDestination: DestinationPayload?
    @Published public private(set) var parkingSpot: DestinationPayload? =
        UserDefaults.standard.data(forKey: "altima.link.parking").flatMap { try? JSONDecoder().decode(DestinationPayload.self, from: $0) }

    public func clearParkingSpot() {
        parkingSpot = nil
        UserDefaults.standard.removeObject(forKey: "altima.link.parking")
    }
    @Published public private(set) var remoteLibrary: [RemoteMediaItem] = []
    @Published public private(set) var lastStatus: PlaybackStatusPayload?
    @Published public private(set) var logs: [String] = []

    public let multipeer = MultipeerLinkTransport(role: .browser)

    private var browser: NWBrowser?
    private var tcpConnection: NWConnection?
    private var hotspotListener: NWListener?
    private var hotspotConnection: NWConnection?
    private var heartbeatTimer: Timer?
    private var frameBuffer = AltimaLinkFrameBuffer()
    private var hotspotFrameBuffer = AltimaLinkFrameBuffer()
    private let queue = DispatchQueue(label: "com.altimaos.link-client")

    public init() {
        wireMultipeer()
    }

    private func wireMultipeer() {
        multipeer.onPeerConnected = { [weak self] peerName in
            guard let self else { return }
            self.connectedHostName = peerName
            self.activeTransportLabel = "Multipeer P2P"
            self.stateMachine.transition(to: .connected, reason: "Multipeer P2P connected: \(peerName)")
            self.multipeer.send(.hello(HelloPayload(deviceName: UIDevice.current.name, role: "iphone-companion")), reliable: true)
            self.startHeartbeat()
            self.appendLog("Connected via Multipeer P2P to \(peerName)")
        }
        multipeer.onPeerDisconnected = { [weak self] in
            guard let self else { return }
            if self.tcpConnection == nil && self.hotspotConnection == nil {
                self.connectedHostName = nil
                self.activeTransportLabel = "Searching..."
                self.stateMachine.transition(to: .disconnected, reason: "Multipeer peer left")
            }
        }
        multipeer.onMessage = { [weak self] message in
            self?.handle(message)
        }
    }

    public func startDiscovery() {
        // Layer 1: Multipeer P2P (works over Hotspot + Offline!)
        multipeer.start()
        // Layer 2: Hotspot Direct Host listener (port 47822)
        startHotspotHostListener()
        // Layer 3: Bonjour LAN discovery
        stopBonjourBrowser()
        stateMachine.transition(to: .discovering, reason: "Starting P2P + Hotspot + Bonjour")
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
                    self?.appendLog("Bonjour browse failed: \(err.localizedDescription)")
                }
            }
        }
        newBrowser.start(queue: queue)
        browser = newBrowser
        appendLog("Started P2P + Hotspot(:47822) + Bonjour discovery")
    }

    public func stopDiscovery() {
        stopBonjourBrowser()
        multipeer.stop()
        hotspotListener?.cancel()
        hotspotListener = nil
    }

    private func stopBonjourBrowser() {
        browser?.cancel()
        browser = nil
    }

    private func startHotspotHostListener() {
        guard hotspotListener == nil else { return }
        do {
            let params = NWParameters.tcp
            params.includePeerToPeer = true
            guard let port = NWEndpoint.Port(rawValue: AltimaLinkConstants.hotspotDirectPort) else { return }
            let listener = try NWListener(using: params, on: port)
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    if case .ready = state {
                        self?.appendLog("Hotspot Direct listener ready on port \(AltimaLinkConstants.hotspotDirectPort)")
                    } else if case let .failed(err) = state {
                        self?.appendLog("Hotspot listener failed: \(err.localizedDescription)")
                        self?.hotspotListener = nil
                    }
                }
            }
            listener.newConnectionHandler = { [weak self] incoming in
                Task { @MainActor [weak self] in
                    self?.acceptHotspotConnection(incoming)
                }
            }
            listener.start(queue: queue)
            hotspotListener = listener
        } catch {
            appendLog("Hotspot listener init error: \(error.localizedDescription)")
        }
    }

    private func acceptHotspotConnection(_ conn: NWConnection) {
        hotspotConnection?.cancel()
        hotspotConnection = conn
        hotspotFrameBuffer.reset()
        conn.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch state {
                case .ready:
                    if !self.multipeer.isConnected {
                        self.activeTransportLabel = "Hotspot Direct"
                        self.connectedHostName = "ALTIMA OS (Hotspot)"
                        self.stateMachine.transition(to: .connected, reason: "iPad connected via Hotspot Direct")
                    }
                    self.send(.hello(HelloPayload(deviceName: UIDevice.current.name, role: "iphone-companion")))
                    self.startHeartbeat()
                    self.appendLog("iPad connected via Hotspot Direct (:47822)")
                    self.receiveLoop(on: conn, isHotspot: true)
                case .failed, .cancelled:
                    self.hotspotConnection = nil
                    if !self.multipeer.isConnected && self.tcpConnection == nil {
                        self.connectedHostName = nil
                        self.activeTransportLabel = "Searching..."
                    }
                default:
                    break
                }
            }
        }
        conn.start(queue: queue)
    }

    public func connect(to headUnit: DiscoveredHeadUnit) {
        openTCPConnection(NWConnection(to: headUnit.endpoint, using: tcpParameters()), label: headUnit.name)
    }

    public func connectManually(host: String, port: UInt16 = AltimaLinkConstants.defaultPort) {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let nwPort = NWEndpoint.Port(rawValue: port) else {
            appendLog("Invalid manual host or port.")
            return
        }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(trimmed), port: nwPort)
        openTCPConnection(NWConnection(to: endpoint, using: tcpParameters()), label: "\(trimmed):\(port)")
    }

    private func tcpParameters() -> NWParameters {
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        return params
    }

    private func openTCPConnection(_ newConnection: NWConnection, label: String) {
        tcpConnection?.cancel()
        tcpConnection = newConnection
        frameBuffer.reset()
        stateMachine.transition(to: .pairing, reason: "Connecting TCP to \(label)")
        appendLog("Connecting TCP to \(label)...")

        newConnection.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch state {
                case .ready:
                    if !self.multipeer.isConnected {
                        self.activeTransportLabel = "LAN TCP"
                    }
                    self.stateMachine.transition(to: .connected, reason: "Connected to \(label)")
                    self.connectedHostName = label
                    self.send(.hello(HelloPayload(deviceName: UIDevice.current.name, role: "iphone-companion")))
                    self.startHeartbeat()
                    self.appendLog("Connected via LAN TCP to \(label)")
                    self.receiveLoop(on: newConnection, isHotspot: false)
                case let .failed(error):
                    self.tcpConnection = nil
                    if !self.multipeer.isConnected && self.hotspotConnection == nil {
                        self.stateMachine.transition(to: .failed, reason: error.localizedDescription)
                        self.connectedHostName = nil
                        self.activeTransportLabel = "Searching..."
                    }
                    self.appendLog("TCP failed: \(error.localizedDescription)")
                case .cancelled:
                    self.tcpConnection = nil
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
        tcpConnection?.cancel()
        tcpConnection = nil
        hotspotConnection?.cancel()
        hotspotConnection = nil
        frameBuffer.reset()
        hotspotFrameBuffer.reset()
        multipeer.stop()
        connectedHostName = nil
        activeTransportLabel = "Disconnected"
        stateMachine.transition(to: .disconnected, reason: "Disconnected")
    }

    private func startHeartbeat() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.connectedHostName != nil else { return }
                self.send(.ping(Date()), reliable: true)
            }
        }
    }

    public func send(_ message: AltimaLinkMessage, reliable: Bool = true) {
        if multipeer.isConnected {
            multipeer.send(message, reliable: reliable)
            return
        }
        let target = hotspotConnection ?? tcpConnection
        guard let connection = target else { return }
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

    private func receiveLoop(on connection: NWConnection, isHotspot: Bool) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] content, _, isComplete, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let data = content, !data.isEmpty {
                    do {
                        let msgs: [AltimaLinkMessage]
                        if isHotspot {
                            self.hotspotFrameBuffer.append(data)
                            msgs = try self.hotspotFrameBuffer.drainMessages()
                        } else {
                            self.frameBuffer.append(data)
                            msgs = try self.frameBuffer.drainMessages()
                        }
                        for msg in msgs { self.handle(msg) }
                    } catch {
                        self.appendLog("Framing error: \(error.localizedDescription)")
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

    private func handle(_ message: AltimaLinkMessage) {
        switch message {
        case let .hello(payload):
            connectedHostName = payload.deviceName
            appendLog("Paired with \(payload.deviceName)")
        case let .destination(destination):
            guard destination.isValidCoordinate else { return }
            if destination.source == DestinationPayload.parkingSource,
               let encoded = try? JSONEncoder().encode(destination) {
                parkingSpot = destination
                UserDefaults.standard.set(encoded, forKey: "altima.link.parking")
            } else {
                incomingDestination = destination
            }
        case let .playbackStatus(status):
            lastStatus = status
            if let library = status.library { remoteLibrary = library }
        case let .ping(ts):
            send(.pong(ts), reliable: true)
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
