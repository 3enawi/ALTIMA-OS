import CoreLocation
import Foundation

@MainActor
public final class PhoneGPSBroadcaster: NSObject, ObservableObject {
    @Published public private(set) var isBroadcasting: Bool = false
    @Published public private(set) var isSimulatingDrive: Bool = false
    @Published public private(set) var lastSpeedKMH: Double = 0
    @Published public private(set) var lastHeadingDegrees: Double = 0
    @Published public private(set) var lastAccuracyMeters: Double = 0
    @Published public private(set) var sentFixCount: Int = 0
    @Published public private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined

    public var onTelemetry: ((TelemetryPayload) -> Void)?
    public var onHeading: ((Double) -> Void)?

    private let manager = CLLocationManager()
    private var lastHeadingSentAt: Date = .distantPast
    private var simTimer: Timer?
    private var driveSimulator = DriveRouteSimulator()

    public override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .automotiveNavigation
        manager.distanceFilter = kCLDistanceFilterNone // Zero delay — instant live movement!
        manager.headingFilter = 2
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = false
        authorizationStatus = manager.authorizationStatus
    }

    public func toggle() {
        if isBroadcasting { stop() } else { start() }
    }

    public func start() {
        stopSimulatedDrive()
        if authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        manager.startUpdatingLocation()
        manager.startUpdatingHeading()
        isBroadcasting = true
    }

    public func stop() {
        stopSimulatedDrive()
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
        isBroadcasting = false
    }

    public func toggleSimulatedDrive() {
        if isSimulatingDrive {
            stopSimulatedDrive()
        } else {
            startSimulatedDrive()
        }
    }

    public func startSimulatedDrive() {
        stopSimulatedDrive()
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
        isBroadcasting = false
        driveSimulator.reset()
        isSimulatingDrive = true
        emitSimulatedStep(deltaSeconds: 0.2)
        simTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.emitSimulatedStep(deltaSeconds: 0.2)
            }
        }
    }

    public func stopSimulatedDrive() {
        simTimer?.invalidate()
        simTimer = nil
        isSimulatingDrive = false
    }

    private func emitSimulatedStep(deltaSeconds: TimeInterval) {
        let payload = driveSimulator.advance(by: deltaSeconds)
        lastSpeedKMH = max(0, payload.speedMPS * 3.6)
        lastHeadingDegrees = payload.courseDegrees >= 0 ? payload.courseDegrees : lastHeadingDegrees
        lastAccuracyMeters = 5.0
        sentFixCount += 1
        onTelemetry?(payload)
        if payload.courseDegrees >= 0 {
            onHeading?(payload.courseDegrees)
        }
    }
}

extension PhoneGPSBroadcaster: CLLocationManagerDelegate {
    public nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            self?.authorizationStatus = status
        }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let payload = TelemetryPayload(
            latitude: loc.coordinate.latitude,
            longitude: loc.coordinate.longitude,
            speedMPS: max(0, loc.speed),
            courseDegrees: loc.course,
            altitudeMeters: loc.altitude,
            horizontalAccuracy: loc.horizontalAccuracy,
            timestamp: loc.timestamp
        )
        Task { @MainActor [weak self] in
            guard let self, self.isBroadcasting else { return }
            self.lastSpeedKMH = max(0, payload.speedMPS * 3.6)
            self.lastAccuracyMeters = payload.horizontalAccuracy
            self.sentFixCount += 1
            self.onTelemetry?(payload)
        }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let raw = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        guard raw >= 0 else { return }
        Task { @MainActor [weak self] in
            guard let self, self.isBroadcasting else { return }
            let now = Date()
            // Throttle cleanly to ~15 Hz for silky sub-second vision cone rotation without flooding
            guard now.timeIntervalSince(self.lastHeadingSentAt) >= 0.065 else { return }
            self.lastHeadingSentAt = now
            self.lastHeadingDegrees = raw
            self.onHeading?(raw)
        }
    }
}
