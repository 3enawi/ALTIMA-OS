import CoreBluetooth
import Foundation

@MainActor
public final class BluetoothDiagnosticsService: NSObject, ObservableObject, BluetoothService {
    @Published public private(set) var stateDescription: String = "Not initialized"
    @Published public private(set) var isPoweredOn: Bool = false
    @Published public private(set) var isScanning: Bool = false
    @Published public private(set) var discoveredBLEPeripherals: [String] = []

    public let supportsClassicRFCOMM: Bool = false // Hard stock iPadOS platform restriction

    private var centralManager: CBCentralManager?
    private let logger: DiagnosticLogger

    public init(logger: DiagnosticLogger) {
        self.logger = logger
        super.init()
    }

    public func initializeIfNeeded() {
        guard centralManager == nil else { return }
        centralManager = CBCentralManager(delegate: self, queue: .main)
        logger.info("Bluetooth", "Initialized CoreBluetooth central manager (BLE only).")
    }

    public func startBLEScan() {
        initializeIfNeeded()
        guard let cm = centralManager, cm.state == .poweredOn else {
            logger.warn("Bluetooth", "Cannot scan BLE: state is \(stateDescription).")
            return
        }
        discoveredBLEPeripherals.removeAll()
        isScanning = true
        cm.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        logger.info("Bluetooth", "Started BLE diagnostic scan (Classic SDP/RFCOMM unavailable on public API).")
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            self?.stopBLEScan()
        }
    }

    public func stopBLEScan() {
        guard isScanning else { return }
        centralManager?.stopScan()
        isScanning = false
        logger.info("Bluetooth", "Stopped BLE diagnostic scan. Found \(discoveredBLEPeripherals.count) peripherals.")
    }
}

extension BluetoothDiagnosticsService: CBCentralManagerDelegate {
    public nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isPoweredOn = (state == .poweredOn)
            switch state {
            case .poweredOn: self.stateDescription = "Powered On (BLE only)"
            case .poweredOff: self.stateDescription = "Powered Off"
            case .unauthorized: self.stateDescription = "Unauthorized"
            case .unsupported: self.stateDescription = "Unsupported"
            case .resetting: self.stateDescription = "Resetting"
            case .unknown: self.stateDescription = "Unknown"
            @unknown default: self.stateDescription = "Unknown"
            }
            self.logger.info("Bluetooth", "State changed: \(self.stateDescription)")
        }
    }

    public nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? "Unnamed BLE"
        let rssiValue = RSSI.intValue
        Task { @MainActor [weak self] in
            guard let self else { return }
            let entry = "\(name) (\(rssiValue) dBm)"
            if !self.discoveredBLEPeripherals.contains(entry), self.discoveredBLEPeripherals.count < 30 {
                self.discoveredBLEPeripherals.append(entry)
            }
        }
    }
}
