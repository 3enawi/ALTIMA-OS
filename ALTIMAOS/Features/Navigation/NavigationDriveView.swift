import AVFoundation
import Combine
import CoreLocation
import MapKit
import QuartzCore
import SwiftUI

public enum MapStyleOption: String, CaseIterable, Identifiable {
    case darkOEM = "Dark"
    case satelliteHybrid = "Satellite"
    case daylight = "Day"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .darkOEM: return "moon.fill"
        case .satelliteHybrid: return "globe.americas.fill"
        case .daylight: return "sun.max.fill"
        }
    }

    public var next: MapStyleOption {
        switch self {
        case .darkOEM: return .satelliteHybrid
        case .satelliteHybrid: return .daylight
        case .daylight: return .darkOEM
        }
    }
}

/// Dedicated annotation driven smoothly at 60 FPS directly from CADisplayLink (zero SwiftUI body redraws).
public final class VehicleAnnotation: NSObject, MKAnnotation {
    @objc public dynamic var coordinate: CLLocationCoordinate2D
    public var heading: Double

    public init(coordinate: CLLocationCoordinate2D, heading: Double = 0) {
        self.coordinate = coordinate
        self.heading = heading
    }
}

/// Silky 60 FPS MKMapView with CADisplayLink interpolation, bounded dead-reckoning,
/// directional vision cone, smart user-drag pause, and live map-style switching.
public struct DarkMapKitView: UIViewRepresentable {
    public let locationEngine: LocationAndMotionEngine?
    public let coordinate: CLLocationCoordinate2D?
    public let headingDegrees: Double
    public let destination: FavoriteDestination?
    public let route: MKRoute?
    public let followUser: Bool
    public let isNavigating3D: Bool
    public let mapStyle: MapStyleOption
    public let isInteractive: Bool
    public var onUserPanned: (() -> Void)?
    public var onLongPressCoordinate: ((CLLocationCoordinate2D) -> Void)?

    public init(
        locationEngine: LocationAndMotionEngine? = nil,
        coordinate: CLLocationCoordinate2D?,
        headingDegrees: Double = 0,
        destination: FavoriteDestination?,
        route: MKRoute?,
        followUser: Bool,
        isNavigating3D: Bool = false,
        mapStyle: MapStyleOption = .darkOEM,
        isInteractive: Bool,
        onUserPanned: (() -> Void)? = nil,
        onLongPressCoordinate: ((CLLocationCoordinate2D) -> Void)? = nil
    ) {
        self.locationEngine = locationEngine
        self.coordinate = coordinate
        self.headingDegrees = headingDegrees
        self.destination = destination
        self.route = route
        self.followUser = followUser
        self.isNavigating3D = isNavigating3D
        self.mapStyle = mapStyle
        self.isInteractive = isInteractive
        self.onUserPanned = onUserPanned
        self.onLongPressCoordinate = onLongPressCoordinate
    }

    public func makeCoordinator() -> Coordinator { Coordinator(self) }

    public func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = false
        map.showsCompass = false
        map.showsScale = false
        map.isZoomEnabled = isInteractive
        map.isScrollEnabled = isInteractive
        map.isRotateEnabled = isInteractive
        map.isPitchEnabled = isInteractive
        Self.applyStyle(mapStyle, to: map)

        if isInteractive {
            let lp = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
            lp.minimumPressDuration = 0.55
            map.addGestureRecognizer(lp)
        }

        context.coordinator.attach(mapView: map, engine: locationEngine)
        return map
    }

    public func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self
        map.isZoomEnabled = isInteractive
        map.isScrollEnabled = isInteractive
        map.isRotateEnabled = isInteractive

        if context.coordinator.lastStyle != mapStyle {
            context.coordinator.lastStyle = mapStyle
            Self.applyStyle(mapStyle, to: map)
        }

        // Seed target pose if not yet streaming from Combine
        if context.coordinator.targetCoord == nil, let coord = coordinate {
            context.coordinator.seedPose(coord: coord, heading: headingDegrees)
        }

        // Update destination pin only if changed
        let newDestKey = destination.map { "\($0.latitude),\($0.longitude),\($0.name)" }
        if context.coordinator.lastDestinationKey != newDestKey {
            context.coordinator.lastDestinationKey = newDestKey
            let nonVehiclePins = map.annotations.filter { !($0 is VehicleAnnotation) && !($0 is MKUserLocation) }
            map.removeAnnotations(nonVehiclePins)
            if let destination {
                let pin = MKPointAnnotation()
                pin.coordinate = CLLocationCoordinate2D(latitude: destination.latitude, longitude: destination.longitude)
                pin.title = destination.name
                pin.subtitle = destination.address
                map.addAnnotation(pin)
            }
        }

        // Update route polyline only when route identity changes
        let newRouteID = route.map { ObjectIdentifier($0) }
        if context.coordinator.lastRouteID != newRouteID {
            map.removeOverlays(map.overlays)
            context.coordinator.lastRouteID = newRouteID
            if let route {
                map.addOverlay(route.polyline)
                if !isNavigating3D {
                    context.coordinator.isProgrammaticCameraMove = true
                    map.setVisibleMapRect(route.polyline.boundingMapRect, edgePadding: UIEdgeInsets(top: 120, left: 80, bottom: 130, right: 80), animated: true)
                }
            }
        }

        // Trigger camera mode change cleanly when follow/3D toggles
        if followUser != context.coordinator.lastFollowState || isNavigating3D != context.coordinator.last3DState {
            context.coordinator.lastFollowState = followUser
            context.coordinator.last3DState = isNavigating3D
            if followUser {
                context.coordinator.snapCameraToVehicle(animated: true)
            }
        }
    }

    public static func dismantleUIView(_ uiView: MKMapView, coordinator: Coordinator) {
        coordinator.detach()
    }

    private static func applyStyle(_ style: MapStyleOption, to map: MKMapView) {
        switch style {
        case .darkOEM:
            map.overrideUserInterfaceStyle = .dark
            map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        case .satelliteHybrid:
            map.overrideUserInterfaceStyle = .dark
            map.preferredConfiguration = MKHybridMapConfiguration(elevationStyle: .realistic)
        case .daylight:
            map.overrideUserInterfaceStyle = .light
            map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .default)
        }
    }

    public final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: DarkMapKitView
        private weak var mapView: MKMapView?
        private var poseCancellable: AnyCancellable?
        private var displayLink: CADisplayLink?

        var vehicleAnnotation: VehicleAnnotation?
        var lastRouteID: ObjectIdentifier?
        var lastDestinationKey: String?
        var lastStyle: MapStyleOption?
        var lastFollowState: Bool = true
        var last3DState: Bool = false
        var isProgrammaticCameraMove: Bool = false

        // Interpolation & bounded dead-reckoning state
        var targetCoord: CLLocationCoordinate2D?
        private var renderedCoord: CLLocationCoordinate2D?
        private var targetHeading: Double = 0
        private var renderedHeading: Double = 0
        private var targetSpeedMPS: Double = 0
        private var lastFixTime: CFTimeInterval = 0
        private var lastFrameTime: CFTimeInterval = 0
        private var lastCameraSyncTime: CFTimeInterval = 0

        init(_ parent: DarkMapKitView) {
            self.parent = parent
            self.lastStyle = parent.mapStyle
            self.lastFollowState = parent.followUser
            self.last3DState = parent.isNavigating3D
        }

        func attach(mapView: MKMapView, engine: LocationAndMotionEngine?) {
            self.mapView = mapView
            poseCancellable?.cancel()
            if let engine {
                poseCancellable = engine.livePoseSubject
                    .receive(on: DispatchQueue.main)
                    .sink { [weak self] pose in
                        self?.ingestPose(pose)
                    }
            }
            displayLink?.invalidate()
            let dl = CADisplayLink(target: self, selector: #selector(onDisplayFrame(_:)))
            dl.preferredFramesPerSecond = 60
            dl.add(to: .main, forMode: .common)
            displayLink = dl
        }

        func detach() {
            displayLink?.invalidate()
            displayLink = nil
            poseCancellable?.cancel()
            poseCancellable = nil
        }

        func seedPose(coord: CLLocationCoordinate2D, heading: Double) {
            targetCoord = coord
            renderedCoord = coord
            targetHeading = heading
            renderedHeading = heading
            lastFixTime = CACurrentMediaTime()
            ensureAnnotation(at: coord, heading: heading)
            snapCameraToVehicle(animated: false)
        }

        private func ingestPose(_ pose: LiveVehiclePose) {
            let newCoord = CLLocationCoordinate2D(latitude: pose.latitude, longitude: pose.longitude)
            if targetCoord == nil {
                seedPose(coord: newCoord, heading: pose.headingDegrees)
            } else {
                targetCoord = newCoord
                targetHeading = pose.headingDegrees
                targetSpeedMPS = max(0, pose.speedMPS)
                lastFixTime = CACurrentMediaTime()
            }
        }

        private func ensureAnnotation(at coord: CLLocationCoordinate2D, heading: Double) {
            guard let mapView else { return }
            if let existing = vehicleAnnotation {
                existing.coordinate = coord
                existing.heading = heading
            } else {
                let marker = VehicleAnnotation(coordinate: coord, heading: heading)
                vehicleAnnotation = marker
                mapView.addAnnotation(marker)
            }
        }

        @objc private func onDisplayFrame(_ link: CADisplayLink) {
            guard let mapView, let baseTarget = targetCoord, let current = renderedCoord else { return }
            let now = link.timestamp
            let dt = lastFrameTime > 0 ? min(0.1, max(0.001, now - lastFrameTime)) : (1.0 / 60.0)
            lastFrameTime = now

            // Bounded forward dead-reckoning (max 1.4s extrapolate when moving > 0.8 m/s)
            let age = min(1.4, max(0, now - lastFixTime))
            let goalCoord: CLLocationCoordinate2D
            if targetSpeedMPS >= 0.8 && age > 0 {
                let distMeters = targetSpeedMPS * age
                let rad = targetHeading * .pi / 180.0
                let dLat = (distMeters * cos(rad)) / 111_320.0
                let cosLat = max(0.1, cos(baseTarget.latitude * .pi / 180.0))
                let dLon = (distMeters * sin(rad)) / (111_320.0 * cosLat)
                goalCoord = CLLocationCoordinate2D(latitude: baseTarget.latitude + dLat, longitude: baseTarget.longitude + dLon)
            } else {
                goalCoord = baseTarget
            }

            // Exponential smoothing toward goal at 60 FPS
            let posAlpha = min(1.0, dt * 8.5)
            let nextLat = current.latitude + (goalCoord.latitude - current.latitude) * posAlpha
            let nextLon = current.longitude + (goalCoord.longitude - current.longitude) * posAlpha
            let nextCoord = CLLocationCoordinate2D(latitude: nextLat, longitude: nextLon)
            renderedCoord = nextCoord

            // Shortest angular delta for heading rotation
            var deltaAngle = (targetHeading - renderedHeading).truncatingRemainder(dividingBy: 360)
            if deltaAngle > 180 { deltaAngle -= 360 }
            if deltaAngle < -180 { deltaAngle += 360 }
            let headAlpha = min(1.0, dt * 12.0)
            renderedHeading = (renderedHeading + deltaAngle * headAlpha + 360).truncatingRemainder(dividingBy: 360)

            // Move puck + rotate vision cone relative to camera heading (prevents 2x spin in 3D heading-up mode)
            let relativeDeg = renderedHeading - mapView.camera.heading
            if let existing = vehicleAnnotation {
                existing.coordinate = nextCoord
                existing.heading = renderedHeading
                if let view = mapView.view(for: existing) {
                    view.transform = CGAffineTransform(rotationAngle: CGFloat(relativeDeg * .pi / 180.0))
                }
            } else {
                ensureAnnotation(at: nextCoord, heading: renderedHeading)
            }

            // Smooth camera follow (throttled lightly so MapKit tiles never choke)
            if parent.followUser && (now - lastCameraSyncTime) >= 0.05 {
                lastCameraSyncTime = now
                isProgrammaticCameraMove = true
                if parent.isNavigating3D {
                    let lookAhead = Self.offsetCoordinate(from: nextCoord, distanceMeters: 85.0, bearingDegrees: renderedHeading)
                    let cam = MKMapCamera(
                        lookingAtCenter: lookAhead,
                        fromDistance: 420,
                        pitch: 58,
                        heading: renderedHeading
                    )
                    mapView.setCamera(cam, animated: false)
                } else {
                    mapView.setCenter(nextCoord, animated: false)
                }
            }
        }

        private static func offsetCoordinate(from coord: CLLocationCoordinate2D, distanceMeters: Double, bearingDegrees: Double) -> CLLocationCoordinate2D {
            let rad = bearingDegrees * .pi / 180.0
            let dLat = (distanceMeters * cos(rad)) / 111_320.0
            let cosLat = max(0.1, cos(coord.latitude * .pi / 180.0))
            let dLon = (distanceMeters * sin(rad)) / (111_320.0 * cosLat)
            return CLLocationCoordinate2D(latitude: coord.latitude + dLat, longitude: coord.longitude + dLon)
        }

        func snapCameraToVehicle(animated: Bool) {
            guard let mapView, let coord = renderedCoord ?? targetCoord else { return }
            isProgrammaticCameraMove = true
            if parent.isNavigating3D {
                let lookAhead = Self.offsetCoordinate(from: coord, distanceMeters: 85.0, bearingDegrees: renderedHeading)
                let cam = MKMapCamera(lookingAtCenter: lookAhead, fromDistance: 420, pitch: 58, heading: renderedHeading)
                mapView.setCamera(cam, animated: animated)
            } else {
                let region = MKCoordinateRegion(center: coord, latitudinalMeters: 950, longitudinalMeters: 950)
                mapView.setRegion(region, animated: animated)
            }
        }

        public func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            if isProgrammaticCameraMove {
                isProgrammaticCameraMove = false
                return
            }
            if let gestures = mapView.subviews.first?.gestureRecognizers {
                let userInteracting = gestures.contains { $0.state == .began || $0.state == .changed }
                if userInteracting && parent.followUser {
                    parent.onUserPanned?()
                }
            }
        }

        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began,
                  let mapView = gesture.view as? MKMapView else { return }
            let point = gesture.location(in: mapView)
            let coord = mapView.convert(point, toCoordinateFrom: mapView)
            parent.onLongPressCoordinate?(coord)
        }

        public func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let vehicle = annotation as? VehicleAnnotation {
                let id = "altima-vision-cone-puck"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: id)
                    ?? MKAnnotationView(annotation: vehicle, reuseIdentifier: id)
                view.annotation = vehicle
                view.canShowCallout = false
                let size = CGSize(width: 96, height: 96)
                let renderer = UIGraphicsImageRenderer(size: size)
                view.image = renderer.image { ctx in
                    let cg = ctx.cgContext
                    let center = CGPoint(x: 48, y: 48)

                    // Directional Vision Cone projecting forward (up)
                    let conePath = UIBezierPath()
                    conePath.move(to: center)
                    conePath.addArc(withCenter: center, radius: 44, startAngle: -.pi * 0.72, endAngle: -.pi * 0.28, clockwise: true)
                    conePath.close()
                    cg.saveGState()
                    cg.addPath(conePath.cgPath)
                    cg.clip()
                    let colors = [
                        UIColor(red: 220 / 255, green: 38 / 255, blue: 38 / 255, alpha: 0.42).cgColor,
                        UIColor(red: 220 / 255, green: 38 / 255, blue: 38 / 255, alpha: 0.0).cgColor
                    ] as CFArray
                    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                        cg.drawRadialGradient(grad, startCenter: center, startRadius: 6, endCenter: center, endRadius: 44, options: [])
                    }
                    cg.restoreGState()

                    // Machined center chevron puck
                    cg.setFillColor(UIColor.white.cgColor)
                    cg.fillEllipse(in: CGRect(x: 35, y: 35, width: 26, height: 26))
                    let chevron = UIBezierPath()
                    chevron.move(to: CGPoint(x: 48, y: 39))
                    chevron.addLine(to: CGPoint(x: 56, y: 55))
                    chevron.addLine(to: CGPoint(x: 48, y: 51))
                    chevron.addLine(to: CGPoint(x: 40, y: 55))
                    chevron.close()
                    cg.setFillColor(UIColor(red: 220 / 255, green: 38 / 255, blue: 38 / 255, alpha: 1.0).cgColor)
                    cg.addPath(chevron.cgPath)
                    cg.fillPath()
                }
                let relativeDeg = vehicle.heading - mapView.camera.heading
                view.transform = CGAffineTransform(rotationAngle: CGFloat(relativeDeg * .pi / 180.0))
                return view
            }
            return nil
        }

        public func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let poly = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: poly)
                renderer.strokeColor = UIColor(red: 220 / 255, green: 38 / 255, blue: 38 / 255, alpha: 1.0)
                renderer.lineWidth = 7
                renderer.lineCap = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}

/// Primary Full-Bleed Industrial Cockpit Canvas (Home & Navigation unified).
public struct NavigationDriveView: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var searchQuery: String = ""
    @State private var searchResults: [MKMapItem] = []
    @State private var activeRoute: MKRoute?
    @State private var routeError: String?
    @State private var activeStepIndex: Int = 0
    @State private var isFollowingUser: Bool = true
    @State private var isNavigating3D: Bool = false
    @State private var mapStyle: MapStyleOption = .darkOEM
    @State private var voiceGuidanceEnabled: Bool = true
    @State private var lastSpokenStepIndex: Int = -1
    @State private var synthesizer = AVSpeechSynthesizer()

    public var body: some View {
        let palette = env.palette
        let l10n = env.l10n

        ZStack {
            // 100% Edge-to-Edge Full-Bleed 60 FPS Live Map
            DarkMapKitView(
                locationEngine: env.location,
                coordinate: env.location.currentCoordinate,
                headingDegrees: env.location.headingDegrees,
                destination: env.selectedDestination,
                route: activeRoute,
                followUser: isFollowingUser,
                isNavigating3D: isNavigating3D,
                mapStyle: mapStyle,
                isInteractive: true,
                onUserPanned: { isFollowingUser = false },
                onLongPressCoordinate: { coord in
                    let dest = FavoriteDestination(
                        name: env.language == .arabic ? "موقع محدد" : "Pinned Location",
                        address: String(format: "%.4f, %.4f", coord.latitude, coord.longitude),
                        latitude: coord.latitude,
                        longitude: coord.longitude
                    )
                    env.selectedDestination = dest
                    calculateRoute(to: dest)
                }
            )
            .ignoresSafeArea(edges: .horizontal)

            // Floating Machined Instrument Overlays
            VStack(spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    // Top-Left: Precision Search Bar + Quick Category Filter Strip
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(palette.secondaryText)
                            TextField(l10n.searchPlaces, text: $searchQuery)
                                .textFieldStyle(.plain)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(palette.primaryText)
                                .onSubmit { performSearch(query: searchQuery) }
                            if !searchQuery.isEmpty || !searchResults.isEmpty {
                                Button {
                                    searchQuery = ""
                                    searchResults = []
                                    routeError = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(palette.secondaryText)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 42)
                        .background(machinedPanel(palette: palette, radius: 10))

                        // Google-Maps-style horizontal quick filter chips
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                filterChip(env.language == .arabic ? "المنزل" : "Home", icon: "house.fill", palette: palette) {
                                    if let home = env.library.favorites.first(where: { $0.name.lowercased().contains("home") || $0.name.contains("بيت") || $0.name.contains("منزل") }) {
                                        env.selectedDestination = home
                                        calculateRoute(to: home)
                                    } else {
                                        searchQuery = "Home"
                                        performSearch(query: "Home")
                                    }
                                }
                                filterChip(env.language == .arabic ? "العمل" : "Work", icon: "briefcase.fill", palette: palette) {
                                    if let work = env.library.favorites.first(where: { $0.name.lowercased().contains("work") || $0.name.contains("عمل") }) {
                                        env.selectedDestination = work
                                        calculateRoute(to: work)
                                    } else {
                                        searchQuery = "Work"
                                        performSearch(query: "Work")
                                    }
                                }
                                filterChip(env.language == .arabic ? "وقود" : "Fuel", icon: "fuelpump.fill", palette: palette) {
                                    performSearch(query: "Gas Station")
                                }
                                filterChip(env.language == .arabic ? "مستشفيات" : "Hospitals", icon: "cross.case.fill", palette: palette) {
                                    performSearch(query: "Hospital")
                                }
                                filterChip(env.language == .arabic ? "بقالة" : "Grocery", icon: "cart.fill", palette: palette) {
                                    performSearch(query: "Supermarket")
                                }
                                filterChip(env.language == .arabic ? "مطاعم" : "Food", icon: "fork.knife", palette: palette) {
                                    performSearch(query: "Restaurant")
                                }
                                filterChip(env.language == .arabic ? "مساجد" : "Mosques", icon: "moon.stars.fill", palette: palette) {
                                    performSearch(query: "Mosque")
                                }
                            }
                        }

                        // Floating Search Results Dropdown
                        if !searchResults.isEmpty {
                            ScrollView {
                                VStack(spacing: 1) {
                                    ForEach(Array(searchResults.prefix(6).enumerated()), id: \.offset) { _, item in
                                        Button {
                                            let dest = FavoriteDestination(
                                                name: item.name ?? "Destination",
                                                address: item.placemark.title ?? "",
                                                latitude: item.placemark.coordinate.latitude,
                                                longitude: item.placemark.coordinate.longitude
                                            )
                                            searchResults = []
                                            env.selectedDestination = dest
                                            calculateRoute(to: dest)
                                        } label: {
                                            HStack(spacing: 10) {
                                                Image(systemName: "mappin").foregroundStyle(palette.accent)
                                                VStack(alignment: .leading, spacing: 1) {
                                                    Text(item.name ?? "Place")
                                                        .font(.system(size: 13, weight: .semibold))
                                                        .foregroundStyle(palette.primaryText)
                                                    Text(item.placemark.title ?? "")
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(palette.secondaryText)
                                                        .lineLimit(1)
                                                }
                                                Spacer()
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 9)
                                        }
                                        .buttonStyle(.plain)
                                        Rectangle().fill(palette.border.opacity(0.6)).frame(height: 0.5)
                                    }
                                }
                            }
                            .frame(maxHeight: 240)
                            .background(machinedPanel(palette: palette, radius: 10))
                        }

                        if let routeError {
                            Text(routeError)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(machinedPanel(palette: palette, radius: 8))
                        }
                    }
                    .frame(maxWidth: 420)

                    Spacer()

                    // Active Turn-by-Turn Instrument Banner (Top-Right when navigating)
                    if let route = activeRoute {
                        let validSteps = route.steps.filter { !$0.instructions.isEmpty }
                        let currentStep = validSteps.indices.contains(activeStepIndex) ? validSteps[activeStepIndex] : nil
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                                .font(.system(size: 26))
                                .foregroundStyle(palette.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(currentStep?.instructions ?? (env.selectedDestination?.name ?? "Route"))
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(2)
                                HStack(spacing: 10) {
                                    Text(String(format: "%.1f km", route.distance / 1000))
                                    Text("\(Int((route.expectedTravelTime / 60).rounded())) min")
                                }
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(palette.accent)
                            }
                            Button { voiceGuidanceEnabled.toggle() } label: {
                                Image(systemName: voiceGuidanceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(palette.primaryText)
                                    .frame(width: 34, height: 34)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(palette.surfaceElevated))
                            }
                            .buttonStyle(.plain)
                            Button {
                                synthesizer.stopSpeaking(at: .immediate)
                                activeRoute = nil
                                isNavigating3D = false
                                env.selectedDestination = nil
                                activeStepIndex = 0
                                lastSpokenStepIndex = -1
                            } label: {
                                Text(env.language == .arabic ? "إنهاء" : "END")
                                    .font(.system(size: 11, weight: .black))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(palette.accent))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                        .frame(maxWidth: 420)
                        .background(machinedPanel(palette: palette, radius: 10))
                    }
                }

                Spacer()

                // Bottom Row: Monumental Speedometer (Left) + Machined Map Controls (Right)
                HStack(alignment: .bottom) {
                    // Swiss Typographic Speedometer (No heavy box)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(Int(env.location.currentSpeedKMH.rounded()))")
                                .font(.system(size: 74, weight: .thin, design: .default))
                                .monospacedDigit()
                                .foregroundStyle(mapStyle == .daylight ? Color.black : Color.white)
                                .shadow(color: .black.opacity(mapStyle == .daylight ? 0.1 : 0.7), radius: 8, x: 0, y: 2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l10n.kmhUnit.uppercased())
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(palette.accent)
                                Text(String(format: "%@ %03.0f°", cardinal(env.location.headingDegrees), env.location.headingDegrees))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(mapStyle == .daylight ? Color.black.opacity(0.7) : Color.white.opacity(0.75))
                            }
                        }
                        HStack(spacing: 6) {
                            Circle()
                                .fill(env.location.source == .unavailable ? Color.orange : Color.green)
                                .frame(width: 6, height: 6)
                            Text(env.linkServer.connectedPeerName != nil ? env.linkServer.activeTransportLabel : env.location.sourceLabel)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(mapStyle == .daylight ? Color.black.opacity(0.8) : Color.white.opacity(0.8))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(machinedPanel(palette: palette, radius: 6))
                    }

                    Spacer()

                    // Bottom-Right Machined Switch Stack + Quick Jump Pills
                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(spacing: 6) {
                            Button {
                                env.location.toggleSimulatedDrive()
                                if env.location.isSimulatingDrive {
                                    isFollowingUser = true
                                    isNavigating3D = true
                                }
                            } label: {
                                Text(env.location.isSimulatingDrive ? "STOP" : "SIM")
                                    .font(.system(size: 11, weight: .black, design: .monospaced))
                                    .foregroundStyle(env.location.isSimulatingDrive ? Color.black : Color.orange)
                                    .frame(width: 50, height: 40)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(env.location.isSimulatingDrive ? Color.orange : palette.surface.opacity(0.92))
                                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(env.location.isSimulatingDrive ? Color.orange : Color.orange.opacity(0.6), lineWidth: 1))
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(env.language == .arabic ? "تجربة قيادة محاكاة" : "Simulated Test Drive")

                            Button {
                                isFollowingUser = true
                                isNavigating3D.toggle()
                            } label: {
                                Text(isNavigating3D ? "3D" : "2D")
                                    .font(.system(size: 12, weight: .black, design: .monospaced))
                                    .foregroundStyle(isNavigating3D ? .white : palette.primaryText)
                                    .frame(width: 44, height: 40)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(isNavigating3D ? palette.accent : palette.surface.opacity(0.92))
                                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.border, lineWidth: 1))
                                    )
                            }
                            .buttonStyle(.plain)

                            Button {
                                mapStyle = mapStyle.next
                            } label: {
                                Image(systemName: mapStyle.iconName)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(palette.primaryText)
                                    .frame(width: 44, height: 40)
                                    .background(machinedPanel(palette: palette, radius: 10))
                            }
                            .buttonStyle(.plain)

                            Button {
                                isFollowingUser = true
                            } label: {
                                Image(systemName: isFollowingUser ? "location.fill" : "location")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(isFollowingUser ? palette.accent : .white)
                                    .frame(width: 44, height: 40)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(isFollowingUser ? palette.surface.opacity(0.92) : palette.accent)
                                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.border, lineWidth: 1))
                                    )
                            }
                            .buttonStyle(.plain)
                        }

                        // Compact Pinned Zyryn & In-App YouTube Jump Pills
                        HStack(spacing: 6) {
                            Button {
                                if env.parkedConfirmed {
                                    env.openExternalURL(primary: "zyryn://", fallback: "https://apps.apple.com/app/id6789322932")
                                } else {
                                    env.preferredCinemaTab = 1
                                    env.activeSection = .cinema
                                }
                            } label: {
                                Label("ZYRYN", systemImage: "play.tv.fill")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .frame(height: 32)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(palette.accent))
                            }
                            .buttonStyle(.plain)

                            Button {
                                env.openInAppYouTube()
                            } label: {
                                Label("YOUTUBE", systemImage: "play.rectangle.fill")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundStyle(palette.primaryText)
                                    .padding(.horizontal, 10)
                                    .frame(height: 32)
                                    .background(machinedPanel(palette: palette, radius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(14)

            if env.location.isSimulatingDrive {
                VStack {
                    HStack(spacing: 8) {
                        Image(systemName: "steeringwheel")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.black)
                        Text(env.language == .arabic ? "وضع محاكاة القيادة (اختبار فقط — ليس GPS حقيقي)" : "SIMULATED DRIVE · NOT REAL GPS")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(.black)
                        Button {
                            env.location.stopSimulatedDrive()
                        } label: {
                            Text(env.language == .arabic ? "إيقاف" : "STOP")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.black))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.orange))
                    .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
                    .padding(.top, 12)
                    Spacer()
                }
                .allowsHitTesting(true)
            }
        }
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("--ci-nav-3d") {
                isFollowingUser = true
                isNavigating3D = true
            }
        }
        .onChange(of: env.selectedDestination) { _, newDest in
            if let newDest { calculateRoute(to: newDest) }
        }
        .onChange(of: env.location.currentCoordinate?.latitude ?? 0) { _, _ in
            advanceStepIfApproaching()
        }
    }

    private func machinedPanel(palette: AltimaPalette, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(palette.surface.opacity(0.92))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            )
    }

    private func filterChip(_ title: String, icon: String, palette: AltimaPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(palette.accent)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(machinedPanel(palette: palette, radius: 8))
        }
        .buttonStyle(.plain)
    }

    private func cardinal(_ degrees: Double) -> String {
        let dirs = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let idx = Int(((degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) + 22.5) / 45.0) % 8
        return dirs[idx]
    }

    private func performSearch(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        routeError = nil
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = trimmed
        if let coord = env.location.currentCoordinate {
            req.region = MKCoordinateRegion(center: coord, latitudinalMeters: 40_000, longitudinalMeters: 40_000)
        }
        MKLocalSearch(request: req).start { response, error in
            Task { @MainActor in
                if let error {
                    routeError = error.localizedDescription
                    return
                }
                searchResults = response?.mapItems ?? []
            }
        }
    }

    private func calculateRoute(to destination: FavoriteDestination) {
        routeError = nil
        let destCoord = CLLocationCoordinate2D(latitude: destination.latitude, longitude: destination.longitude)
        guard let origin = env.location.currentCoordinate else {
            routeError = env.language == .arabic
                ? "بانتظار GPS من ALTIMA Link لحساب المسار."
                : "Waiting for GPS from ALTIMA Link to compute route."
            return
        }
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destCoord))
        request.transportType = .automobile
        MKDirections(request: request).calculate { response, error in
            Task { @MainActor in
                if let error {
                    routeError = error.localizedDescription
                    return
                }
                guard let route = response?.routes.first else { return }
                activeRoute = route
                activeStepIndex = 0
                lastSpokenStepIndex = -1
                isFollowingUser = true
                isNavigating3D = true
                speakCurrentStep()
            }
        }
    }

    private func advanceStepIfApproaching() {
        guard let route = activeRoute, let coord = env.location.currentCoordinate else { return }
        let validSteps = route.steps.filter { !$0.instructions.isEmpty }
        guard activeStepIndex + 1 < validSteps.count else { return }
        let nextStep = validSteps[activeStepIndex + 1]
        guard nextStep.polyline.pointCount > 0 else { return }
        let stepCoord = nextStep.polyline.points()[0].coordinate
        let dist = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
            .distance(from: CLLocation(latitude: stepCoord.latitude, longitude: stepCoord.longitude))
        if dist < 60 {
            activeStepIndex += 1
            speakCurrentStep()
        }
    }

    private func speakCurrentStep() {
        guard voiceGuidanceEnabled, let route = activeRoute else { return }
        let validSteps = route.steps.filter { !$0.instructions.isEmpty }
        guard validSteps.indices.contains(activeStepIndex),
              lastSpokenStepIndex != activeStepIndex else { return }
        lastSpokenStepIndex = activeStepIndex
        let utterance = AVSpeechUtterance(string: validSteps[activeStepIndex].instructions)
        utterance.voice = AVSpeechSynthesisVoice(language: env.language == .arabic ? "ar-SA" : "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.stopSpeaking(at: .word)
        synthesizer.speak(utterance)
    }
}
