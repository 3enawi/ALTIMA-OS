import AVFoundation
import CoreLocation
import MapKit
import SwiftUI

/// Dedicated annotation moved live from iPhone GPS Bridge OR iPad local GPS.
public final class VehicleAnnotation: NSObject, MKAnnotation {
    @objc public dynamic var coordinate: CLLocationCoordinate2D
    public var heading: Double

    public init(coordinate: CLLocationCoordinate2D, heading: Double = 0) {
        self.coordinate = coordinate
        self.heading = heading
    }
}

public struct DarkMapKitView: UIViewRepresentable {
    public let coordinate: CLLocationCoordinate2D?
    public let headingDegrees: Double
    public let destination: FavoriteDestination?
    public let route: MKRoute?
    public let followUser: Bool
    public let isNavigating3D: Bool
    public let isInteractive: Bool
    public var onLongPressCoordinate: ((CLLocationCoordinate2D) -> Void)?

    public init(
        coordinate: CLLocationCoordinate2D?,
        headingDegrees: Double = 0,
        destination: FavoriteDestination?,
        route: MKRoute?,
        followUser: Bool,
        isNavigating3D: Bool = false,
        isInteractive: Bool,
        onLongPressCoordinate: ((CLLocationCoordinate2D) -> Void)? = nil
    ) {
        self.coordinate = coordinate
        self.headingDegrees = headingDegrees
        self.destination = destination
        self.route = route
        self.followUser = followUser
        self.isNavigating3D = isNavigating3D
        self.isInteractive = isInteractive
        self.onLongPressCoordinate = onLongPressCoordinate
    }

    public func makeCoordinator() -> Coordinator { Coordinator(self) }

    public func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.overrideUserInterfaceStyle = .dark
        map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        map.showsUserLocation = false // We draw our own live bridged VehicleAnnotation (works on Wi-Fi-only iPad!)
        map.showsCompass = false
        map.showsScale = false
        map.isZoomEnabled = isInteractive
        map.isScrollEnabled = isInteractive
        map.isRotateEnabled = isInteractive
        map.isPitchEnabled = isInteractive

        if isInteractive {
            let lp = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
            lp.minimumPressDuration = 0.55
            map.addGestureRecognizer(lp)
        }
        return map
    }

    public func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self
        map.isZoomEnabled = isInteractive
        map.isScrollEnabled = isInteractive
        map.isRotateEnabled = isInteractive

        // Update live vehicle marker smoothly without recreating it
        if let coord = coordinate {
            if let existing = context.coordinator.vehicleAnnotation {
                existing.heading = headingDegrees
                UIView.animate(withDuration: 0.4) {
                    existing.coordinate = coord
                }
                if let view = map.view(for: existing) {
                    UIView.animate(withDuration: 0.35) {
                        view.transform = CGAffineTransform(rotationAngle: CGFloat(headingDegrees * .pi / 180.0))
                    }
                }
            } else {
                let marker = VehicleAnnotation(coordinate: coord, heading: headingDegrees)
                context.coordinator.vehicleAnnotation = marker
                map.addAnnotation(marker)
            }
        }

        // Replace destination pin only when changed
        let nonVehiclePins = map.annotations.filter { !($0 is VehicleAnnotation) && !($0 is MKUserLocation) }
        map.removeAnnotations(nonVehiclePins)
        if let destination {
            let pin = MKPointAnnotation()
            pin.coordinate = CLLocationCoordinate2D(latitude: destination.latitude, longitude: destination.longitude)
            pin.title = destination.name
            pin.subtitle = destination.address
            map.addAnnotation(pin)
        }

        // Replace route polyline only when object identity changes
        let newRouteID = route.map { ObjectIdentifier($0) }
        if context.coordinator.lastRouteID != newRouteID {
            map.removeOverlays(map.overlays)
            context.coordinator.lastRouteID = newRouteID
            if let route {
                map.addOverlay(route.polyline)
                if !isNavigating3D {
                    map.setVisibleMapRect(route.polyline.boundingMapRect, edgePadding: UIEdgeInsets(top: 80, left: 60, bottom: 80, right: 60), animated: true)
                }
            }
        }

        // Camera control
        if isNavigating3D, let coord = coordinate {
            let camera = MKMapCamera(
                lookingAtCenter: coord,
                fromDistance: 460,
                pitch: 56,
                heading: headingDegrees >= 0 ? headingDegrees : 0
            )
            map.setCamera(camera, animated: true)
        } else if followUser, let coord = coordinate {
            let region = MKCoordinateRegion(center: coord, latitudinalMeters: 1_200, longitudinalMeters: 1_200)
            map.setRegion(region, animated: true)
        } else if route == nil, let destination, !followUser {
            let coord = CLLocationCoordinate2D(latitude: destination.latitude, longitude: destination.longitude)
            let region = MKCoordinateRegion(center: coord, latitudinalMeters: 2_000, longitudinalMeters: 2_000)
            map.setRegion(region, animated: true)
        }
    }

    public final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: DarkMapKitView
        var vehicleAnnotation: VehicleAnnotation?
        var lastRouteID: ObjectIdentifier?

        init(_ parent: DarkMapKitView) {
            self.parent = parent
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
                let id = "altima-vehicle-puck"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: id)
                    ?? MKAnnotationView(annotation: vehicle, reuseIdentifier: id)
                view.annotation = vehicle
                view.canShowCallout = false
                let size = CGSize(width: 44, height: 44)
                let renderer = UIGraphicsImageRenderer(size: size)
                view.image = renderer.image { ctx in
                    let cg = ctx.cgContext
                    cg.setFillColor(UIColor(red: 224 / 255, green: 58 / 255, blue: 62 / 255, alpha: 0.25).cgColor)
                    cg.fillEllipse(in: CGRect(x: 2, y: 2, width: 40, height: 40))
                    let path = UIBezierPath()
                    path.move(to: CGPoint(x: 22, y: 8))
                    path.addLine(to: CGPoint(x: 34, y: 33))
                    path.addLine(to: CGPoint(x: 22, y: 27))
                    path.addLine(to: CGPoint(x: 10, y: 33))
                    path.close()
                    cg.setFillColor(UIColor(red: 224 / 255, green: 58 / 255, blue: 62 / 255, alpha: 1.0).cgColor)
                    cg.addPath(path.cgPath)
                    cg.fillPath()
                    cg.setStrokeColor(UIColor.white.cgColor)
                    cg.setLineWidth(2.2)
                    cg.addPath(path.cgPath)
                    cg.strokePath()
                }
                view.transform = CGAffineTransform(rotationAngle: CGFloat(vehicle.heading * .pi / 180.0))
                return view
            }
            return nil
        }

        public func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let poly = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: poly)
                renderer.strokeColor = UIColor(red: 224 / 255, green: 58 / 255, blue: 62 / 255, alpha: 1.0)
                renderer.lineWidth = 7
                renderer.lineCap = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}

public struct NavigationDriveView: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var searchQuery: String = ""
    @State private var searchResults: [MKMapItem] = []
    @State private var activeRoute: MKRoute?
    @State private var routeError: String?
    @State private var activeStepIndex: Int = 0
    @State private var isNavigating3D: Bool = false
    @State private var voiceGuidanceEnabled: Bool = true
    @State private var lastSpokenStepIndex: Int = -1
    @State private var showExternalApps: Bool = false
    @State private var synthesizer = AVSpeechSynthesizer()

    public var body: some View {
        let palette = env.palette
        let l10n = env.l10n

        HStack(spacing: 14) {
            // Left Control Panel (Search + Quick POI + Results/Favorites)
            VStack(spacing: 12) {
                OEMCard(palette: palette, padding: 12) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            TextField(l10n.searchPlaces, text: $searchQuery)
                                .textFieldStyle(.plain)
                                .foregroundStyle(palette.primaryText)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                                .onSubmit { performSearch(query: searchQuery) }
                            Button { performSearch(query: searchQuery) } label: {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(palette.accent))
                            }
                        }

                        // 1-Tap Quick POI chips (stay 100% inside ALTIMA OS!)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                poiChip(env.language == .arabic ? "بنزين" : "Gas", query: "Gas Station", icon: "fuelpump.fill", palette: palette)
                                poiChip(env.language == .arabic ? "قهوة" : "Coffee", query: "Coffee", icon: "cup.and.saucer.fill", palette: palette)
                                poiChip(env.language == .arabic ? "مسجد" : "Mosque", query: "Mosque", icon: "moon.stars.fill", palette: palette)
                                poiChip(env.language == .arabic ? "مواقف" : "Parking", query: "Parking", icon: "parkingsign", palette: palette)
                                poiChip(env.language == .arabic ? "مطعم" : "Food", query: "Restaurant", icon: "fork.knife", palette: palette)
                            }
                        }

                        // Live GPS Source + Speed pill
                        HStack(spacing: 8) {
                            Circle()
                                .fill(env.location.source == .unavailable ? Color.orange : Color.green)
                                .frame(width: 8, height: 8)
                            Text(env.location.sourceLabel)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                            Spacer()
                            Text("\(Int(env.location.currentSpeedKMH.rounded())) \(l10n.kmhUnit)")
                                .font(.system(size: 14, weight: .black, design: .monospaced))
                                .foregroundStyle(palette.primaryText)
                        }

                        if env.location.source == .unavailable {
                            Text(env.language == .arabic
                                 ? "افتح ALTIMA Link على الآيفون لتشغيل الخريطة الحية بالوقت الفعلي — أو اضغط مطولاً على الخريطة لتحديد وجهة."
                                 : "Open ALTIMA Link on iPhone for live moving GPS — or long-press the map to drop a pin.")
                                .font(.system(size: 11))
                                .foregroundStyle(.orange)
                        }
                    }
                }

                if let routeError {
                    Text(routeError)
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 6)
                }

                // Search results or favorites
                ScrollView {
                    VStack(spacing: 8) {
                        if !searchResults.isEmpty {
                            ForEach(Array(searchResults.enumerated()), id: \.offset) { _, item in
                                Button {
                                    let dest = FavoriteDestination(
                                        name: item.name ?? "Destination",
                                        address: item.placemark.title ?? "",
                                        latitude: item.placemark.coordinate.latitude,
                                        longitude: item.placemark.coordinate.longitude
                                    )
                                    env.selectedDestination = dest
                                    calculateRoute(to: dest)
                                } label: {
                                    OEMCard(palette: palette, padding: 12, cornerRadius: 12) {
                                        HStack {
                                            Image(systemName: "mappin.circle.fill").foregroundStyle(palette.accent)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.name ?? "Unknown")
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundStyle(palette.primaryText)
                                                Text(item.placemark.title ?? "")
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(palette.secondaryText)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                                                .foregroundStyle(palette.accent)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        } else {
                            ForEach(env.library.favorites) { fav in
                                Button {
                                    env.selectedDestination = fav
                                    calculateRoute(to: fav)
                                } label: {
                                    OEMCard(palette: palette, padding: 12, cornerRadius: 12) {
                                        HStack {
                                            Image(systemName: fav.iconName).foregroundStyle(palette.accent)
                                            VStack(alignment: .leading) {
                                                Text(fav.name)
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundStyle(palette.primaryText)
                                                Text(fav.address)
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(palette.secondaryText)
                                            }
                                            Spacer()
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // Collapsed optional external launchers (stay in-app by default!)
                DisclosureGroup(
                    env.language == .arabic ? "تطبيقات خرائط خارجية (اختياري)" : "External Map Apps (Optional)",
                    isExpanded: $showExternalApps
                ) {
                    HStack(spacing: 8) {
                        navAppButton("Google", url: googleMapsURL(), fallback: "https://maps.google.com", palette: palette)
                        navAppButton("Waze", url: wazeURL(), fallback: "https://waze.com/ul", palette: palette)
                        navAppButton("Apple", url: appleMapsURL(), fallback: "https://maps.apple.com", palette: palette)
                    }
                    .padding(.top, 6)
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.secondaryText)
            }
            .frame(width: 330)

            // Main Live 3D MapKit View with CarPlay-style Turn Banner Overlay
            ZStack(alignment: .top) {
                DarkMapKitView(
                    coordinate: env.location.currentCoordinate,
                    headingDegrees: env.location.headingDegrees,
                    destination: env.selectedDestination,
                    route: activeRoute,
                    followUser: activeRoute == nil || isNavigating3D,
                    isNavigating3D: isNavigating3D,
                    isInteractive: true,
                    onLongPressCoordinate: { coord in
                        let dest = FavoriteDestination(
                            name: env.language == .arabic ? "موقع محدد على الخريطة" : "Pinned Location",
                            address: String(format: "%.4f, %.4f", coord.latitude, coord.longitude),
                            latitude: coord.latitude,
                            longitude: coord.longitude
                        )
                        env.selectedDestination = dest
                        calculateRoute(to: dest)
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border, lineWidth: 1))

                // CarPlay-Style Live Turn-by-Turn Banner
                if let route = activeRoute {
                    let validSteps = route.steps.filter { !$0.instructions.isEmpty }
                    let currentStep = validSteps.indices.contains(activeStepIndex) ? validSteps[activeStepIndex] : nil
                    HStack(spacing: 14) {
                        Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(palette.accent)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(currentStep?.instructions ?? (env.selectedDestination?.name ?? "Navigating"))
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                            HStack(spacing: 12) {
                                Text(String(format: "%.1f km", route.distance / 1000))
                                Text("\(Int((route.expectedTravelTime / 60).rounded())) min")
                                if let step = currentStep, step.distance > 0 {
                                    Text(String(format: "• %.0f m", step.distance))
                                }
                            }
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color(white: 0.8))
                        }
                        Spacer()
                        Button {
                            voiceGuidanceEnabled.toggle()
                        } label: {
                            Image(systemName: voiceGuidanceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 42)
                                .background(Circle().fill(Color.white.opacity(0.16)))
                        }
                        Button {
                            isNavigating3D.toggle()
                        } label: {
                            Text(isNavigating3D ? "3D" : "2D")
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 42)
                                .background(Circle().fill(isNavigating3D ? palette.accent : Color.white.opacity(0.16)))
                        }
                        Button {
                            synthesizer.stopSpeaking(at: .immediate)
                            activeRoute = nil
                            isNavigating3D = false
                            env.selectedDestination = nil
                            activeStepIndex = 0
                            lastSpokenStepIndex = -1
                        } label: {
                            Text(env.language == .arabic ? "إنهاء" : "End")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(Color.red.opacity(0.85)))
                        }
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(red: 15 / 255, green: 18 / 255, blue: 24 / 255).opacity(0.94))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                    )
                    .padding(14)
                }
            }
        }
        .padding(16)
        .onChange(of: env.selectedDestination) { _, newDest in
            if let newDest { calculateRoute(to: newDest) }
        }
        .onChange(of: env.location.currentCoordinate?.latitude ?? 0) { _, _ in
            advanceStepIfApproaching()
        }
    }

    private func poiChip(_ title: String, query: String, icon: String, palette: AltimaPalette) -> some View {
        Button {
            searchQuery = query
            performSearch(query: query)
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(palette.primaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Capsule().fill(palette.surfaceElevated))
                .overlay(Capsule().strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func navAppButton(_ title: String, url: String, fallback: String, palette: AltimaPalette) -> some View {
        Button {
            env.openExternalURL(primary: url, fallback: fallback)
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(palette.primaryText)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func performSearch(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        routeError = nil
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = trimmed
        if let coord = env.location.currentCoordinate {
            req.region = MKCoordinateRegion(center: coord, latitudinalMeters: 50_000, longitudinalMeters: 50_000)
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
                ? "بانتظار إشارة GPS (افتح ALTIMA Link على الآيفون) لحساب المسار والتوجيه الصوتي."
                : "Waiting for GPS (open ALTIMA Link on iPhone) to compute route & voice guidance."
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
        let count = nextStep.polyline.pointCount
        guard count > 0 else { return }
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

    private func googleMapsURL() -> String {
        if let d = env.selectedDestination {
            return "comgooglemaps://?daddr=\(d.latitude),\(d.longitude)&directionsmode=driving"
        }
        return "comgooglemaps://"
    }

    private func wazeURL() -> String {
        if let d = env.selectedDestination {
            return "waze://?ll=\(d.latitude),\(d.longitude)&navigate=yes"
        }
        return "waze://"
    }

    private func appleMapsURL() -> String {
        if let d = env.selectedDestination {
            return "maps://?daddr=\(d.latitude),\(d.longitude)"
        }
        return "maps://"
    }
}
