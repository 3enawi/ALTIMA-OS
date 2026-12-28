import Combine
import CoreLocation
import CoreMotion
import Foundation

public enum TelemetrySource: String {
    case iphoneBridge = "ALTIMA Link GPS"
    case ipadLocal = "iPad Local GPS"
    case simulatedDrive = "SIMULATED DRIVE (TEST)"
    case unavailable = "No GPS Signal"
}

@MainActor
public final class LocationAndMotionEngine: NSObject, ObservableObject, LocationProvider {
    @Published public private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published public private(set) var currentCoordinate: CLLocationCoordinate2D?
    @Published public private(set) var currentSpeedKMH: Double = 0
    @Published public private(set) var headingDegrees: Double = 0
    @Published public private(set) var altitudeMeters: Double = 0
    @Published public private(set) var accuracyMeters: Double = 0
    @Published public private(set) var source: TelemetrySource = .unavailable
    @Published public private(set) var isSimulatingDrive: Bool = false

    // Trip computer (derived from GPS only — not vehicle CAN bus)
    @Published public private(set) var tripDistanceKM: Double = 0
    @Published public private(set) var maxSpeedKMH: Double = 0
    @Published public private(set) var tripStartDate: Date = Date()

    // 0–100 km/h GPS acceleration timer
    @Published public private(set) var accelTimerArmed: Bool = false
    @Published public private(set) var accelTimerRunning: Bool = false
    @Published public private(set) var lastZeroToHundredSeconds: Double?
    @Published public private(set) var currentAccelElapsed: Double = 0
    private var accelStartDate: Date?

    // G-Force (CoreMotion)
    @Published public private(set) var gForceLateral: Double = 0
    @Published public private(set) var gForceLongitudinal: Double = 0
    @Published public private(set) var peakGForce: Double = 0
    @Published public private(set) var motionAvailable: Bool = false
    private var baselineX: Double = 0
    private var baselineY: Double = 0

    public var sourceLabel: String { source.rawValue }
    /// Direct 15–20 Hz pose stream consumed by DarkMapKitView's CADisplayLink without forcing SwiftUI redraws.
    public let livePoseSubject = PassthroughSubject<LiveVehiclePose, Never>()

    private let locationManager = CLLocationManager()
    private let motionManager = CMMotionManager()
    private var lastIPhoneFixDate: Date?
    private var lastPhoneFixTimestamp: Date?

    public func parkingCoordinate(now: Date = Date()) -> CLLocationCoordinate2D? {
        guard source == .iphoneBridge, currentSpeedKMH < 3,
              accuracyMeters.isFinite, (0...40).contains(accuracyMeters),
              let received = lastIPhoneFixDate, (0...5).contains(now.timeIntervalSince(received)),
              let timestamp = lastPhoneFixTimestamp, (-5...12).contains(now.timeIntervalSince(timestamp)),
              let coordinate = currentCoordinate, CLLocationCoordinate2DIsValid(coordinate) else { return nil }
        return coordinate
    }
    private var lastTripCoordinate: CLLocation?
    private var simTimer: Timer?
    private var driveSimulator = DriveRouteSimulator()
    private let logger: DiagnosticLogger

    public init(logger: DiagnosticLogger) {
        self.logger = logger
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = 2
        authorizationStatus = locationManager.authorizationStatus
        motionAvailable = motionManager.isAccelerometerAvailable
    }

    public func requestLocationPermission() {
        locationManager.requestWhenInUseAuthorization()
    }

    public func startLocationUpdates() {
        if authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        }
        locationManager.startUpdatingLocation()
        locationManager.startUpdatingHeading()
    }

    public func stopLocationUpdates() {
        locationManager.stopUpdatingLocation()
        locationManager.stopUpdatingHeading()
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
        driveSimulator.reset()
        isSimulatingDrive = true
        source = .simulatedDrive
        emitSimulatedDriveStep(deltaSeconds: 0.2)
        simTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.emitSimulatedDriveStep(deltaSeconds: 0.2)
            }
        }
        logger.info("Simulation", "Started TEST DRIVE simulation (not real GPS).")
    }

    public func stopSimulatedDrive() {
        simTimer?.invalidate()
        simTimer = nil
        if isSimulatingDrive {
            isSimulatingDrive = false
            source = lastIPhoneFixDate != nil ? .iphoneBridge : .unavailable
            logger.info("Simulation", "Stopped TEST DRIVE simulation.")
        }
    }

    private func emitSimulatedDriveStep(deltaSeconds: TimeInterval) {
        let payload = driveSimulator.advance(by: deltaSeconds)
        source = .simulatedDrive
        let coord = CLLocationCoordinate2D(latitude: payload.latitude, longitude: payload.longitude)
        let speedKMH = max(0, payload.speedMPS * 3.6)
        let heading = payload.courseDegrees >= 0 ? payload.courseDegrees : headingDegrees
        livePoseSubject.send(
            LiveVehiclePose(
                latitude: payload.latitude,
                longitude: payload.longitude,
                speedMPS: max(0, payload.speedMPS),
                headingDegrees: heading,
                timestamp: payload.timestamp
            )
        )
        updateNavigationMetrics(
            coordinate: coord,
            speedKMH: speedKMH,
            course: heading,
            altitude: payload.altitudeMeters,
            accuracy: payload.horizontalAccuracy
        )
    }

    public func expireStalePhoneFix(now: Date = Date()) {
        guard !isSimulatingDrive, source == .iphoneBridge || source == .simulatedDrive,
              let lastIPhoneFixDate, now.timeIntervalSince(lastIPhoneFixDate) > 5 else { return }
        source = .unavailable
        currentSpeedKMH = 0
        lastTripCoordinate = nil
        if accelTimerArmed || accelTimerRunning { cancelAccelTimer() }
    }

    public func ingestPhoneTelemetry(_ payload: TelemetryPayload) {
        guard payload.speedMPS.isFinite, payload.horizontalAccuracy >= 0,
              CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: payload.latitude, longitude: payload.longitude)) else { return }
        if isSimulatingDrive {
            simTimer?.invalidate()
            simTimer = nil
            isSimulatingDrive = false
            logger.info("Simulation", "Stopped local TEST DRIVE simulation because companion telemetry arrived.")
        }
        lastIPhoneFixDate = Date()
        lastPhoneFixTimestamp = payload.timestamp
        source = payload.isSimulated == true ? .simulatedDrive : .iphoneBridge
        let coord = CLLocationCoordinate2D(latitude: payload.latitude, longitude: payload.longitude)
        let speedKMH = max(0, payload.speedMPS * 3.6)
        let activeHeading = payload.courseDegrees >= 0 ? payload.courseDegrees : headingDegrees
        livePoseSubject.send(
            LiveVehiclePose(
                latitude: payload.latitude,
                longitude: payload.longitude,
                speedMPS: max(0, payload.speedMPS),
                headingDegrees: activeHeading,
                timestamp: payload.timestamp
            )
        )
        updateNavigationMetrics(
            coordinate: coord,
            speedKMH: speedKMH,
            course: activeHeading,
            altitude: payload.altitudeMeters,
            accuracy: payload.horizontalAccuracy
        )
    }

    public func ingestPhoneHeading(_ degrees: Double) {
        let normalized = degrees.truncatingRemainder(dividingBy: 360)
        let cleanHeading = normalized < 0 ? normalized + 360 : normalized
        if abs(cleanHeading - headingDegrees) >= 2.0 {
            headingDegrees = cleanHeading
        }
        if source == .iphoneBridge || source == .simulatedDrive, let coord = currentCoordinate {
            livePoseSubject.send(
                LiveVehiclePose(
                    latitude: coord.latitude,
                    longitude: coord.longitude,
                    speedMPS: max(0, currentSpeedKMH / 3.6),
                    headingDegrees: cleanHeading,
                    timestamp: Date()
                )
            )
        }
    }

    private func updateNavigationMetrics(
        coordinate: CLLocationCoordinate2D,
        speedKMH: Double,
        course: Double,
        altitude: Double,
        accuracy: Double
    ) {
        currentCoordinate = coordinate
        currentSpeedKMH = speedKMH
        if course >= 0 { headingDegrees = course }
        altitudeMeters = altitude
        accuracyMeters = accuracy
        if source == .simulatedDrive {
            lastTripCoordinate = nil
            if accelTimerArmed || accelTimerRunning { cancelAccelTimer() }
            return
        }
        if speedKMH > maxSpeedKMH { maxSpeedKMH = speedKMH }

        let loc = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        if let prev = lastTripCoordinate {
            let delta = loc.distance(from: prev)
            if delta >= 3 && delta < 500 {
                tripDistanceKM += delta / 1000.0
            }
        }
        lastTripCoordinate = loc

        // 0–100 km/h GPS timer state
        if accelTimerArmed && !accelTimerRunning && speedKMH >= 3.0 {
            accelTimerArmed = false
            accelTimerRunning = true
            accelStartDate = Date()
            currentAccelElapsed = 0
        }
        if accelTimerRunning, let start = accelStartDate {
            currentAccelElapsed = Date().timeIntervalSince(start)
            if speedKMH >= 100.0 {
                lastZeroToHundredSeconds = currentAccelElapsed
                accelTimerRunning = false
                logger.info("Performance", String(format: "GPS 0-100 km/h completed: %.2f s", currentAccelElapsed))
            }
        }
    }

    public func armAccelTimer() {
        accelTimerRunning = false
        accelStartDate = nil
        currentAccelElapsed = 0
        accelTimerArmed = true
        logger.info("Performance", "0-100 km/h GPS timer armed (closed-area safe use only).")
    }

    public func cancelAccelTimer() {
        accelTimerArmed = false
        accelTimerRunning = false
        accelStartDate = nil
        currentAccelElapsed = 0
    }

    public func resetTrip() {
        tripDistanceKM = 0
        maxSpeedKMH = 0
        lastTripCoordinate = nil
        tripStartDate = Date()
        peakGForce = 0
    }

    public func startMotionUpdates(thermalState: ProcessInfo.ThermalState) {
        guard motionManager.isAccelerometerAvailable else { return }
        if thermalState == .serious || thermalState == .critical {
            stopMotionUpdates()
            logger.warn("Motion", "Stopped G-Force sensor to protect thermal stability.")
            return
        }
        guard !motionManager.isAccelerometerActive else { return }
        motionManager.accelerometerUpdateInterval = 1.0 / 30.0
        motionManager.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let self, let acc = data?.acceleration else { return }
            let lat = acc.x - self.baselineX
            let lon = acc.y - self.baselineY
            self.gForceLateral = lat
            self.gForceLongitudinal = lon
            let total = hypot(lat, lon)
            if total > self.peakGForce { self.peakGForce = total }
        }
    }

    public func stopMotionUpdates() {
        if motionManager.isAccelerometerActive {
            motionManager.stopAccelerometerUpdates()
        }
    }

    public func calibrateGForce() {
        baselineX += gForceLateral
        baselineY += gForceLongitudinal
        peakGForce = 0
        logger.info("Motion", "G-Force gauge calibrated to current mount angle.")
    }
}

extension LocationAndMotionEngine: CLLocationManagerDelegate {
    public nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            self?.authorizationStatus = status
        }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.isSimulatingDrive { return }
            // Prefer iPhone GPS bridge if fresh (< 4s old)
            if let phoneDate = self.lastIPhoneFixDate, Date().timeIntervalSince(phoneDate) < 4.0 {
                return
            }
            self.source = .ipadLocal
            let activeHeading = latest.course >= 0 ? latest.course : self.headingDegrees
            self.livePoseSubject.send(
                LiveVehiclePose(
                    latitude: latest.coordinate.latitude,
                    longitude: latest.coordinate.longitude,
                    speedMPS: max(0, latest.speed),
                    headingDegrees: activeHeading,
                    timestamp: latest.timestamp
                )
            )
            self.updateNavigationMetrics(
                coordinate: latest.coordinate,
                speedKMH: max(0, latest.speed * 3.6),
                course: activeHeading,
                altitude: latest.altitude,
                accuracy: latest.horizontalAccuracy
            )
        }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let heading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.isSimulatingDrive { return }
            if let phoneDate = self.lastIPhoneFixDate, Date().timeIntervalSince(phoneDate) < 4.0 {
                return
            }
            if abs(heading - self.headingDegrees) >= 2.0 {
                self.headingDegrees = heading
            }
            if let coord = self.currentCoordinate {
                self.livePoseSubject.send(
                    LiveVehiclePose(
                        latitude: coord.latitude,
                        longitude: coord.longitude,
                        speedMPS: max(0, self.currentSpeedKMH / 3.6),
                        headingDegrees: heading,
                        timestamp: Date()
                    )
                )
            }
        }
    }
}
