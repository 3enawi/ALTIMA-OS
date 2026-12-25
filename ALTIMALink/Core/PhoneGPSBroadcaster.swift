import CoreLocation
import Foundation

@MainActor
public final class PhoneGPSBroadcaster: NSObject, ObservableObject {
    @Published public private(set) var isBroadcasting: Bool = false
    @Published public private(set) var lastSpeedKMH: Double = 0
    @Published public private(set) var lastAccuracyMeters: Double = 0
    @Published public private(set) var sentFixCount: Int = 0
    @Published public private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined

    public var onTelemetry: ((TelemetryPayload) -> Void)?

    private let manager = CLLocationManager()

    public override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = 2
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = false
        authorizationStatus = manager.authorizationStatus
    }

    public func toggle() {
        if isBroadcasting { stop() } else { start() }
    }

    public func start() {
        if authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        manager.startUpdatingLocation()
        isBroadcasting = true
    }

    public func stop() {
        manager.stopUpdatingLocation()
        isBroadcasting = false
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
}
