import Foundation
import MultipeerConnectivity
import UIKit

public enum MultipeerRole: String {
    case advertiser // iPad head unit (ALTIMA OS)
    case browser    // iPhone companion (ALTIMA Link)
}

/// Low-latency peer-to-peer transport using Apple Bluetooth + AWDL Wi-Fi (works over Personal Hotspot & offline).
@MainActor
public final class MultipeerLinkTransport: NSObject, ObservableObject {
    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var connectedPeerName: String?
    @Published public private(set) var statusText: String = "Idle"

    public var onMessage: ((AltimaLinkMessage) -> Void)?
    public var onPeerConnected: ((String) -> Void)?
    public var onPeerDisconnected: (() -> Void)?

    public var isConnected: Bool { !session.connectedPeers.isEmpty }

    private let role: MultipeerRole
    private let localPeerID: MCPeerID
    private let session: MCSession
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    public init(role: MultipeerRole) {
        self.role = role
        let safeName = Self.safePeerName(UIDevice.current.name)
        self.localPeerID = MCPeerID(displayName: safeName)
        self.session = MCSession(peer: localPeerID, securityIdentity: nil, encryptionPreference: .required)
        super.init()
        self.session.delegate = self
    }

    public func start() {
        stop()
        isRunning = true
        switch role {
        case .advertiser:
            let adv = MCNearbyServiceAdvertiser(
                peer: localPeerID,
                discoveryInfo: ["role": "ipad-headunit"],
                serviceType: AltimaLinkConstants.multipeerServiceType
            )
            adv.delegate = self
            adv.startAdvertisingPeer()
            advertiser = adv
            statusText = "Advertising P2P (\(AltimaLinkConstants.multipeerServiceType))"
        case .browser:
            let br = MCNearbyServiceBrowser(
                peer: localPeerID,
                serviceType: AltimaLinkConstants.multipeerServiceType
            )
            br.delegate = self
            br.startBrowsingForPeers()
            browser = br
            statusText = "Scanning P2P (\(AltimaLinkConstants.multipeerServiceType))"
        }
    }

    public func stop() {
        advertiser?.stopAdvertisingPeer()
        advertiser = nil
        browser?.stopBrowsingForPeers()
        browser = nil
        session.disconnect()
        isRunning = false
        connectedPeerName = nil
        statusText = "Stopped"
    }

    public func restartDiscoveryIfNeeded() {
        guard !isConnected else { return }
        start()
    }

    @discardableResult
    public func send(_ message: AltimaLinkMessage, reliable: Bool) -> Bool {
        let peers = session.connectedPeers
        guard !peers.isEmpty, let data = try? encoder.encode(message) else { return false }
        do {
            try session.send(data, toPeers: peers, with: reliable ? .reliable : .unreliable)
            return true
        } catch {
            statusText = "Send error: \(error.localizedDescription)"
            return false
        }
    }

    private static func safePeerName(_ raw: String) -> String {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? "ALTIMA" : cleaned
        var result = ""
        for ch in base {
            let candidate = result + String(ch)
            if candidate.utf8.count > 40 { break }
            result = candidate
        }
        return result.isEmpty ? "ALTIMA" : result
    }
}

extension MultipeerLinkTransport: MCSessionDelegate {
    public nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let name = peerID.displayName
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch state {
            case .connected:
                self.connectedPeerName = name
                self.statusText = "Connected P2P: \(name)"
                self.onPeerConnected?(name)
            case .connecting:
                self.statusText = "Connecting P2P: \(name)..."
            case .notConnected:
                if self.session.connectedPeers.isEmpty {
                    self.connectedPeerName = nil
                    self.statusText = self.role == .advertiser ? "Advertising P2P..." : "Scanning P2P..."
                    self.onPeerDisconnected?()
                }
            @unknown default:
                break
            }
        }
    }

    public nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor [weak self] in
            guard let self,
                  let msg = try? self.decoder.decode(AltimaLinkMessage.self, from: data) else { return }
            self.onMessage?(msg)
        }
    }

    public nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    public nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    public nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension MultipeerLinkTransport: MCNearbyServiceAdvertiserDelegate {
    public nonisolated func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didReceiveInvitationFromPeer peerID: MCPeerID,
        withContext context: Data?,
        invitationHandler: @escaping (Bool, MCSession?) -> Void
    ) {
        Task { @MainActor [weak self] in
            guard let self else {
                invitationHandler(false, nil)
                return
            }
            invitationHandler(true, self.session)
        }
    }

    public nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        Task { @MainActor [weak self] in
            self?.statusText = "P2P advertiser error: \(error.localizedDescription)"
        }
    }
}

extension MultipeerLinkTransport: MCNearbyServiceBrowserDelegate {
    public nonisolated func browser(
        _ browser: MCNearbyServiceBrowser,
        foundPeer peerID: MCPeerID,
        withDiscoveryInfo info: [String: String]?
    ) {
        let isHeadUnit = (info?["role"] == "ipad-headunit") || info == nil
        guard isHeadUnit else { return }
        Task { @MainActor [weak self] in
            guard let self, !self.session.connectedPeers.contains(peerID) else { return }
            self.statusText = "Inviting \(peerID.displayName)..."
            browser.invitePeer(peerID, to: self.session, withContext: nil, timeout: 10)
        }
    }

    public nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}

    public nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        Task { @MainActor [weak self] in
            self?.statusText = "P2P browser error: \(error.localizedDescription)"
        }
    }
}
