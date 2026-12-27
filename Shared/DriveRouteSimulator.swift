import Foundation

public struct DriveWaypoint: Sendable, Equatable {
    public let latitude: Double
    public let longitude: Double
    public let targetSpeedKMH: Double

    public init(latitude: Double, longitude: Double, targetSpeedKMH: Double) {
        self.latitude = latitude
        self.longitude = longitude
        self.targetSpeedKMH = targetSpeedKMH
    }
}

/// Deterministic road-loop simulator for testing live map motion, 3D chase camera,
/// vision-cone rotation, and iPhone -> iPad telemetry streaming without driving.
/// Coordinates follow a ~4.5 km curved loop around Al Khan Corniche -> Al Majaz, Sharjah, UAE.
public struct DriveRouteSimulator: Sendable {
    public static let defaultLoop: [DriveWaypoint] = [
        DriveWaypoint(latitude: 25.32480, longitude: 55.36620, targetSpeedKMH: 48),
        DriveWaypoint(latitude: 25.32645, longitude: 55.36710, targetSpeedKMH: 62),
        DriveWaypoint(latitude: 25.32820, longitude: 55.36835, targetSpeedKMH: 72),
        DriveWaypoint(latitude: 25.32985, longitude: 55.37005, targetSpeedKMH: 76),
        DriveWaypoint(latitude: 25.33115, longitude: 55.37215, targetSpeedKMH: 58),
        DriveWaypoint(latitude: 25.33245, longitude: 55.37410, targetSpeedKMH: 42),
        DriveWaypoint(latitude: 25.33385, longitude: 55.37525, targetSpeedKMH: 34),
        DriveWaypoint(latitude: 25.33520, longitude: 55.37665, targetSpeedKMH: 52),
        DriveWaypoint(latitude: 25.33640, longitude: 55.37885, targetSpeedKMH: 68),
        DriveWaypoint(latitude: 25.33710, longitude: 55.38145, targetSpeedKMH: 78),
        DriveWaypoint(latitude: 25.33685, longitude: 55.38410, targetSpeedKMH: 64),
        DriveWaypoint(latitude: 25.33565, longitude: 55.38635, targetSpeedKMH: 38),
        DriveWaypoint(latitude: 25.33375, longitude: 55.38775, targetSpeedKMH: 32),
        DriveWaypoint(latitude: 25.33155, longitude: 55.38755, targetSpeedKMH: 54),
        DriveWaypoint(latitude: 25.32955, longitude: 55.38615, targetSpeedKMH: 68),
        DriveWaypoint(latitude: 25.32785, longitude: 55.38385, targetSpeedKMH: 74),
        DriveWaypoint(latitude: 25.32645, longitude: 55.38095, targetSpeedKMH: 70),
        DriveWaypoint(latitude: 25.32535, longitude: 55.37760, targetSpeedKMH: 62),
        DriveWaypoint(latitude: 25.32465, longitude: 55.37410, targetSpeedKMH: 48),
        DriveWaypoint(latitude: 25.32435, longitude: 55.37080, targetSpeedKMH: 36),
        DriveWaypoint(latitude: 25.32445, longitude: 55.36820, targetSpeedKMH: 40)
    ]

    public let waypoints: [DriveWaypoint]
    private var segmentIndex: Int = 0
    private var distanceIntoSegmentMeters: Double = 0
    private var currentSpeedMPS: Double = 8.0
    private var lastHeadingDegrees: Double = 0

    public init(waypoints: [DriveWaypoint] = DriveRouteSimulator.defaultLoop) {
        self.waypoints = waypoints.count >= 2 ? waypoints : Self.defaultLoop
        self.lastHeadingDegrees = Self.initialBearing(from: self.waypoints[0], to: self.waypoints[1])
    }

    public mutating func reset() {
        segmentIndex = 0
        distanceIntoSegmentMeters = 0
        currentSpeedMPS = 8.0
        lastHeadingDegrees = Self.initialBearing(from: waypoints[0], to: waypoints[1])
    }

    public mutating func advance(by deltaSeconds: TimeInterval) -> TelemetryPayload {
        let dt = deltaSeconds.isFinite ? max(0.01, min(2.0, deltaSeconds)) : 0.2
        let count = waypoints.count

        let endWP = waypoints[(segmentIndex + 1) % count]
        let targetSpeedMPS = max(2.0, endWP.targetSpeedKMH / 3.6)

        // Smooth acceleration/braking toward segment target speed
        let accelRate = targetSpeedMPS >= currentSpeedMPS ? 3.2 : 4.6
        let maxStep = accelRate * dt
        if abs(targetSpeedMPS - currentSpeedMPS) <= maxStep {
            currentSpeedMPS = targetSpeedMPS
        } else {
            currentSpeedMPS += (targetSpeedMPS > currentSpeedMPS ? maxStep : -maxStep)
        }
        currentSpeedMPS = max(1.0, min(32.0, currentSpeedMPS))

        var remaining = currentSpeedMPS * dt
        var guardIterations = 0
        while remaining > 0 && guardIterations < count + 2 {
            guardIterations += 1
            let a = waypoints[segmentIndex % count]
            let b = waypoints[(segmentIndex + 1) % count]
            let segLength = Self.haversineMeters(from: a, to: b)
            if segLength < 0.05 {
                segmentIndex = (segmentIndex + 1) % count
                distanceIntoSegmentMeters = 0
                continue
            }
            let spaceLeft = segLength - distanceIntoSegmentMeters
            if remaining < spaceLeft {
                distanceIntoSegmentMeters += remaining
                remaining = 0
            } else {
                remaining -= spaceLeft
                segmentIndex = (segmentIndex + 1) % count
                distanceIntoSegmentMeters = 0
            }
        }

        let a = waypoints[segmentIndex % count]
        let b = waypoints[(segmentIndex + 1) % count]
        let segLength = max(0.05, Self.haversineMeters(from: a, to: b))
        let fraction = max(0.0, min(1.0, distanceIntoSegmentMeters / segLength))

        let lat = a.latitude + (b.latitude - a.latitude) * fraction
        let lon = a.longitude + (b.longitude - a.longitude) * fraction
        let bearing = Self.initialBearing(from: a, to: b)
        if bearing.isFinite {
            lastHeadingDegrees = Self.normalizeDegrees(bearing)
        }

        let safeLat = lat.isFinite ? lat : Self.defaultLoop[0].latitude
        let safeLon = lon.isFinite ? lon : Self.defaultLoop[0].longitude
        let safeSpeed = currentSpeedMPS.isFinite ? currentSpeedMPS : 0
        let safeHeading = lastHeadingDegrees.isFinite ? Self.normalizeDegrees(lastHeadingDegrees) : 0

        return TelemetryPayload(
            latitude: safeLat,
            longitude: safeLon,
            speedMPS: safeSpeed,
            courseDegrees: safeHeading,
            altitudeMeters: 6.0,
            horizontalAccuracy: 5.0,
            timestamp: Date(),
            isSimulated: true
        )
    }

    public static func haversineMeters(from a: DriveWaypoint, to b: DriveWaypoint) -> Double {
        let earthRadius = 6_371_000.0
        let lat1 = a.latitude * .pi / 180.0
        let lat2 = b.latitude * .pi / 180.0
        let dLat = (b.latitude - a.latitude) * .pi / 180.0
        let dLon = (b.longitude - a.longitude) * .pi / 180.0

        let sinLat = sin(dLat / 2.0)
        let sinLon = sin(dLon / 2.0)
        let h = sinLat * sinLat + cos(lat1) * cos(lat2) * sinLon * sinLon
        let clamped = max(0.0, min(1.0, h))
        return 2.0 * earthRadius * asin(sqrt(clamped))
    }

    public static func initialBearing(from a: DriveWaypoint, to b: DriveWaypoint) -> Double {
        let lat1 = a.latitude * .pi / 180.0
        let lat2 = b.latitude * .pi / 180.0
        let dLon = (b.longitude - a.longitude) * .pi / 180.0

        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let radians = atan2(y, x)
        let degrees = radians * 180.0 / .pi
        return normalizeDegrees(degrees)
    }

    public static func normalizeDegrees(_ degrees: Double) -> Double {
        guard degrees.isFinite else { return 0 }
        let mod = degrees.truncatingRemainder(dividingBy: 360.0)
        return mod < 0 ? mod + 360.0 : mod
    }
}
