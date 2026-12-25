import SwiftUI

public enum AltimaAccentPreset: String, CaseIterable, Identifiable, Codable {
    case nismoCrimson = "Nismo Vermilion"
    case signalAmber = "Signal Amber"
    case porscheSilver = "Polestar Titanium"

    public var id: String { rawValue }

    public var color: Color {
        switch self {
        case .nismoCrimson: return Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255)
        case .signalAmber: return Color(red: 234 / 255, green: 179 / 255, blue: 8 / 255)
        case .porscheSilver: return Color(red: 226 / 255, green: 232 / 255, blue: 240 / 255)
        }
    }
}

public enum AltimaAppearanceMode: String, CaseIterable, Identifiable, Codable {
    case night = "Night"
    case day = "Day"
    case scheduled = "Auto"

    public var id: String { rawValue }
}

/// Precision industrial automotive palette (Polestar / Porsche PCM / Dieter Rams matte obsidian).
public struct AltimaPalette {
    public let background: Color
    public let surface: Color
    public let surfaceElevated: Color
    public let border: Color
    public let primaryText: Color
    public let secondaryText: Color
    public let accent: Color
    public let isDark: Bool

    public static func resolve(mode: AltimaAppearanceMode, accentPreset: AltimaAccentPreset) -> AltimaPalette {
        let useDark: Bool
        switch mode {
        case .night:
            useDark = true
        case .day:
            useDark = false
        case .scheduled:
            let hour = Calendar.current.component(.hour, from: Date())
            useDark = (hour >= 18 || hour < 6)
        }
        if useDark {
            return AltimaPalette(
                background: Color(red: 7 / 255, green: 8 / 255, blue: 10 / 255),      // #07080A pitch obsidian
                surface: Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255),       // #0E1014 matte carbon
                surfaceElevated: Color(red: 20 / 255, green: 23 / 255, blue: 29 / 255), // #14171D anodized
                border: Color(red: 37 / 255, green: 41 / 255, blue: 50 / 255),        // #252932 precision hairline
                primaryText: Color(red: 242 / 255, green: 244 / 255, blue: 247 / 255), // #F2F4F7 instrument white
                secondaryText: Color(red: 125 / 255, green: 133 / 255, blue: 148 / 255), // #7D8594 muted titanium
                accent: accentPreset.color,
                isDark: true
            )
        } else {
            return AltimaPalette(
                background: Color(red: 236 / 255, green: 238 / 255, blue: 242 / 255),
                surface: Color(red: 246 / 255, green: 247 / 255, blue: 249 / 255),
                surfaceElevated: Color.white,
                border: Color(red: 202 / 255, green: 208 / 255, blue: 218 / 255),
                primaryText: Color(red: 15 / 255, green: 17 / 255, blue: 22 / 255),
                secondaryText: Color(red: 90 / 255, green: 98 / 255, blue: 112 / 255),
                accent: accentPreset.color,
                isDark: false
            )
        }
    }
}
