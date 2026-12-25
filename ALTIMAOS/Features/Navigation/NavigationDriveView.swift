import MapKit
import SwiftUI

public struct DarkMapKitView: UIViewRepresentable {
    public let coordinate: CLLocationCoordinate2D?
    public let destination: FavoriteDestination?
    public let route: MKRoute?
    public let followUser: Bool
    public let isInteractive: Bool

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.overrideUserInterfaceStyle = .dark
        map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        map.showsUserLocation = true
        map.showsCompass = false
        map.showsScale = false
        map.isZoomEnabled = isInteractive
        map.isScrollEnabled = isInteractive
        map.isRotateEnabled = isInteractive
        return map
    }

    public func updateUIView(_ map: MKMapView, context: Context) {
        map.isZoomEnabled = isInteractive
        map.isScrollEnabled = isInteractive
        map.isRotateEnabled = isInteractive

        map.removeAnnotations(map.annotations.filter { !($0 is MKUserLocation) })
        map.removeOverlays(map.overlays)

        if let destination {
            let pin = MKPointAnnotation()
            pin.coordinate = CLLocationCoordinate2D(latitude: destination.latitude, longitude: destination.longitude)
            pin.title = destination.name
            pin.subtitle = destination.address
            map.addAnnotation(pin)
        }

        if let route {
            map.addOverlay(route.polyline)
            let rect = route.polyline.boundingMapRect
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 60, left: 60, bottom: 60, right: 60), animated: true)
        } else if followUser, let coordinate {
            let region = MKCoordinateRegion(
                center: coordinate,
                latitudinalMeters: 1_200,
                longitudinalMeters: 1_200
            )
            map.setRegion(region, animated: true)
        } else if let destination {
            let coord = CLLocationCoordinate2D(latitude: destination.latitude, longitude: destination.longitude)
            let region = MKCoordinateRegion(center: coord, latitudinalMeters: 2_000, longitudinalMeters: 2_000)
            map.setRegion(region, animated: true)
        }
    }

    public final class Coordinator: NSObject, MKMapViewDelegate {
        public func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let poly = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: poly)
                renderer.strokeColor = UIColor(red: 224 / 255, green: 58 / 255, blue: 62 / 255, alpha: 1.0)
                renderer.lineWidth = 6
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

    public var body: some View {
        let palette = env.palette
        let l10n = env.l10n

        HStack(spacing: 16) {
            // Left control panel
            VStack(spacing: 14) {
                OEMCard(palette: palette, padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            TextField(l10n.searchPlaces, text: $searchQuery)
                                .textFieldStyle(.plain)
                                .foregroundStyle(palette.primaryText)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                                .onSubmit { performSearch() }
                            Button { performSearch() } label: {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(palette.accent))
                            }
                        }

                        // GPS Source pill
                        HStack(spacing: 8) {
                            Circle()
                                .fill(env.location.source == .unavailable ? Color.orange : Color.green)
                                .frame(width: 8, height: 8)
                            Text(env.location.sourceLabel)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.secondaryText)
                            Spacer()
                            Text("\(Int(env.location.currentSpeedKMH.rounded())) \(l10n.kmhUnit)")
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundStyle(palette.primaryText)
                        }

                        if env.location.source == .unavailable {
                            Text(env.language == .arabic
                                 ? "للآيباد Wi-Fi فقط: فعّل GPS Bridge من تطبيق ALTIMA Link على الآيفون."
                                 : "Wi-Fi-only iPad: Enable GPS Bridge in ALTIMA Link on iPhone.")
                                .font(.system(size: 11))
                                .foregroundStyle(.orange)
                        }
                    }
                }

                // Active Route Info
                if let route = activeRoute {
                    OEMCard(palette: palette, padding: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(env.selectedDestination?.name ?? "Route")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(palette.primaryText)
                            HStack(spacing: 16) {
                                Text(String(format: "%.1f km", route.distance / 1000))
                                Text("\(Int((route.expectedTravelTime / 60).rounded())) min")
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accent)
                            if let next = route.steps.first(where: { !$0.instructions.isEmpty }) {
                                Text(next.instructions)
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.secondaryText)
                            }
                            Button("Clear Route") {
                                activeRoute = nil
                                env.selectedDestination = nil
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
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

                // External Nav App Launchers
                HStack(spacing: 8) {
                    navAppButton("Google", url: googleMapsURL(), fallback: "https://maps.google.com", palette: palette)
                    navAppButton("Waze", url: wazeURL(), fallback: "https://waze.com/ul", palette: palette)
                    navAppButton("Apple", url: appleMapsURL(), fallback: "https://maps.apple.com", palette: palette)
                }
            }
            .frame(width: 330)

            // Main interactive dark MapKit view
            DarkMapKitView(
                coordinate: env.location.currentCoordinate,
                destination: env.selectedDestination,
                route: activeRoute,
                followUser: activeRoute == nil,
                isInteractive: true
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        }
        .padding(18)
        .onChange(of: env.selectedDestination) { _, newDest in
            if let newDest { calculateRoute(to: newDest) }
        }
    }

    private func navAppButton(_ title: String, url: String, fallback: String, palette: AltimaPalette) -> some View {
        Button {
            env.openExternalURL(primary: url, fallback: fallback)
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(palette.primaryText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceElevated))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func performSearch() {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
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
            routeError = "Waiting for GPS location to compute turn-by-turn route."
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
                activeRoute = response?.routes.first
            }
        }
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
