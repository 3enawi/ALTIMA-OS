import Darwin
import Foundation
import UIKit

@MainActor
public final class DeviceHealthMonitor: ObservableObject {
    @Published public private(set) var batteryLevelPercent: Int = -1
    @Published public private(set) var batteryStateLabel: String = "Unknown"
    @Published public private(set) var isCharging: Bool = false
    @Published public private(set) var thermalState: ProcessInfo.ThermalState = .nominal
    @Published public private(set) var thermalLabel: String = "Nominal"
    @Published public private(set) var residentMemoryMB: Double = 0
    @Published public private(set) var deviceModel: String = UIDevice.current.model
    @Published public private(set) var systemVersion: String = UIDevice.current.systemVersion

    private var timer: Timer?
    private var batteryLevelObserver: NSObjectProtocol?
    private var batteryStateObserver: NSObjectProtocol?

    public init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        refresh()
        startMonitoring()
        batteryLevelObserver = NotificationCenter.default.addObserver(
            forName: UIDevice.batteryLevelDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refresh() }
        }
        batteryStateObserver = NotificationCenter.default.addObserver(
            forName: UIDevice.batteryStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refresh() }
        }
    }

    deinit {
        timer?.invalidate()
        if let batteryLevelObserver { NotificationCenter.default.removeObserver(batteryLevelObserver) }
        if let batteryStateObserver { NotificationCenter.default.removeObserver(batteryStateObserver) }
    }

    public func startMonitoring() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    public func stopMonitoring() {
        timer?.invalidate()
        timer = nil
    }

    public func refresh() {
        let level = UIDevice.current.batteryLevel
        let newBattery = level >= 0 ? Int((level * 100.0).rounded()) : -1
        if batteryLevelPercent != newBattery { batteryLevelPercent = newBattery }

        let newStateLabel: String
        let newCharging: Bool
        switch UIDevice.current.batteryState {
        case .charging:
            newStateLabel = "Charging"
            newCharging = true
        case .full:
            newStateLabel = "Full"
            newCharging = true
        case .unplugged:
            newStateLabel = "Unplugged"
            newCharging = false
        case .unknown:
            newStateLabel = "Unknown"
            newCharging = false
        @unknown default:
            newStateLabel = "Unknown"
            newCharging = false
        }
        if batteryStateLabel != newStateLabel { batteryStateLabel = newStateLabel }
        if isCharging != newCharging { isCharging = newCharging }

        let thermal = ProcessInfo.processInfo.thermalState
        if thermalState != thermal { thermalState = thermal }
        let newThermalLabel: String
        switch thermal {
        case .nominal: newThermalLabel = "Nominal"
        case .fair: newThermalLabel = "Fair"
        case .serious: newThermalLabel = "Serious"
        case .critical: newThermalLabel = "Critical"
        @unknown default: newThermalLabel = "Unknown"
        }
        if thermalLabel != newThermalLabel { thermalLabel = newThermalLabel }

        let newMemory = Self.readResidentMemoryMB().rounded()
        if abs(newMemory - residentMemoryMB) >= 2.0 {
            residentMemoryMB = newMemory
        }
    }

    private static func readResidentMemoryMB() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard kerr == KERN_SUCCESS else { return 0 }
        return Double(info.resident_size) / (1024.0 * 1024.0)
    }
}
