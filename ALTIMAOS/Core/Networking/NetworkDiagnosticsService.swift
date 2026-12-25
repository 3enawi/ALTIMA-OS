import Darwin
import Foundation
import Network

public struct NetworkInterfaceInfo: Identifiable, Equatable {
    public let id = UUID()
    public let name: String
    public let address: String
    public let family: String
}

@MainActor
public final class NetworkDiagnosticsService: ObservableObject, DiscoveryService {
    @Published public private(set) var isNetworkAvailable: Bool = false
    @Published public private(set) var pathSummary: String = "Checking..."
    @Published public private(set) var isWiFiConnected: Bool = false
    @Published public private(set) var isExpensive: Bool = false
    @Published public private(set) var interfaces: [NetworkInterfaceInfo] = []
    @Published public private(set) var primaryIPv4: String?
    @Published public private(set) var discoveredBonjourServices: [String] = []
    @Published public private(set) var bonjourStatus: String = "Idle"
    @Published public private(set) var localListenerProbeStatus: String = "Not tested"

    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.altimaos.network-monitor")
    private var browser: NWBrowser?
    private var probeListener: NWListener?
    private let logger: DiagnosticLogger

    public init(logger: DiagnosticLogger) {
        self.logger = logger
        startPathMonitoring()
        refreshInterfaces()
    }

    deinit {
        monitor.cancel()
        browser?.cancel()
        probeListener?.cancel()
    }

    private func startPathMonitoring() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isNetworkAvailable = path.status == .satisfied
                self.isWiFiConnected = path.usesInterfaceType(.wifi)
                self.isExpensive = path.isExpensive
                if path.status == .satisfied {
                    if path.usesInterfaceType(.wifi) {
                        self.pathSummary = "Wi-Fi"
                    } else if path.usesInterfaceType(.cellular) {
                        self.pathSummary = "Cellular"
                    } else if path.usesInterfaceType(.wiredEthernet) {
                        self.pathSummary = "Ethernet"
                    } else {
                        self.pathSummary = "Connected"
                    }
                } else {
                    self.pathSummary = "Offline"
                }
                self.refreshInterfaces()
                self.logger.info("Network", "Path updated: \(self.pathSummary), IPv4=\(self.primaryIPv4 ?? "none")")
            }
        }
        monitor.start(queue: monitorQueue)
    }

    public func refreshInterfaces() {
        var found: [NetworkInterfaceInfo] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else {
            interfaces = []
            primaryIPv4 = nil
            return
        }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            if isUp && !isLoopback, let sa = current.pointee.ifa_addr {
                let family = sa.pointee.sa_family
                if family == UInt8(AF_INET) || family == UInt8(AF_INET6) {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    let name = String(cString: current.pointee.ifa_name)
                    if getnameinfo(
                        sa,
                        socklen_t(sa.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    ) == 0 {
                        let ip = String(cString: hostname)
                        found.append(
                            NetworkInterfaceInfo(
                                name: name,
                                address: ip,
                                family: family == UInt8(AF_INET) ? "IPv4" : "IPv6"
                            )
                        )
                    }
                }
            }
            ptr = current.pointee.ifa_next
        }

        interfaces = found
        primaryIPv4 = found.first(where: { $0.name == "en0" && $0.family == "IPv4" })?.address
            ?? found.first(where: { $0.family == "IPv4" })?.address
    }

    public func startBrowsing() {
        stopBrowsing()
        let descriptor = NWBrowser.Descriptor.bonjour(type: AltimaLinkConstants.serviceType, domain: nil)
        let newBrowser = NWBrowser(for: descriptor, using: .tcp)
        bonjourStatus = "Browsing \(AltimaLinkConstants.serviceType)..."
        newBrowser.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch state {
                case .ready:
                    self.bonjourStatus = "Ready (\(AltimaLinkConstants.serviceType))"
                case let .failed(error):
                    self.bonjourStatus = "Failed: \(error.localizedDescription)"
                    self.logger.error("Bonjour", "Browse failed: \(error.localizedDescription)")
                case .cancelled:
                    self.bonjourStatus = "Stopped"
                default:
                    break
                }
            }
        }
        newBrowser.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.discoveredBonjourServices = results.map { "\($0.endpoint)" }
            }
        }
        newBrowser.start(queue: monitorQueue)
        browser = newBrowser
    }

    public func stopBrowsing() {
        browser?.cancel()
        browser = nil
        if bonjourStatus.hasPrefix("Browsing") || bonjourStatus.hasPrefix("Ready") {
            bonjourStatus = "Stopped"
        }
    }

    public func runListenerProbe() {
        probeListener?.cancel()
        localListenerProbeStatus = "Probing TCP listener..."
        do {
            let listener = try NWListener(using: .tcp, on: .any)
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        let port = listener.port?.rawValue ?? 0
                        self.localListenerProbeStatus = "PASS (ephemeral TCP port \(port))"
                        self.logger.info("NetworkProbe", "TCP listener ready on port \(port)")
                        listener.cancel()
                        self.probeListener = nil
                    case let .failed(error):
                        self.localListenerProbeStatus = "FAIL: \(error.localizedDescription)"
                        self.logger.error("NetworkProbe", "TCP listener failed: \(error.localizedDescription)")
                        listener.cancel()
                        self.probeListener = nil
                    default:
                        break
                    }
                }
            }
            listener.start(queue: monitorQueue)
            probeListener = listener
        } catch {
            localListenerProbeStatus = "FAIL: \(error.localizedDescription)"
            logger.error("NetworkProbe", "Could not create TCP listener: \(error.localizedDescription)")
        }
    }
}
