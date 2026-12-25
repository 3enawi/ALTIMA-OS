import CoreLocation
import Foundation

private struct OpenMeteoResponse: Decodable {
    struct Current: Decodable {
        let temperature_2m: Double
        let weather_code: Int
        let is_day: Int
    }
    let current: Current
}

@MainActor
public final class WeatherService: ObservableObject {
    @Published public private(set) var temperatureC: Int?
    @Published public private(set) var symbolName: String = "cloud"
    @Published public private(set) var isDay: Bool = true
    @Published public private(set) var lastUpdated: Date?

    private var lastFetchCoord: CLLocation?
    private var isFetching = false

    public init() {}

    public func updateIfNeeded(for coordinate: CLLocationCoordinate2D) {
        guard !isFetching else { return }
        let now = Date()
        let newLoc = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        if let lastTime = lastUpdated, let lastLoc = lastFetchCoord {
            let elapsed = now.timeIntervalSince(lastTime)
            let moved = newLoc.distance(from: lastLoc)
            if elapsed < 900 && moved < 5_000 { return }
        }
        Task { await fetch(latitude: coordinate.latitude, longitude: coordinate.longitude, loc: newLoc) }
    }

    private func fetch(latitude: Double, longitude: Double, loc: CLLocation) async {
        isFetching = true
        defer { isFetching = false }
        let urlString = String(
            format: "https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&current=temperature_2m,weather_code,is_day",
            latitude, longitude
        )
        guard let url = URL(string: urlString) else { return }
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            let (data, _) = try await URLSession.shared.data(for: req)
            let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
            temperatureC = Int(decoded.current.temperature_2m.rounded())
            isDay = decoded.current.is_day == 1
            symbolName = Self.sfSymbol(for: decoded.current.weather_code, isDay: isDay)
            lastUpdated = Date()
            lastFetchCoord = loc
        } catch {
            // Silent when offline
        }
    }

    private static func sfSymbol(for code: Int, isDay: Bool) -> String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.fill"
        case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return isDay ? "sun.max.fill" : "moon.fill"
        }
    }
}
