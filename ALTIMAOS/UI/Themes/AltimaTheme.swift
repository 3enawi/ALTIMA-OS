import SwiftUI

public enum AltimaAccentPreset: String, CaseIterable, Identifiable, Codable {
    case nismoCrimson = "Nismo Crimson"
    case porscheSilver = "OEM Silver"
    case glacierBlue = "Glacier Blue"

    public var id: String { rawValue }

    public var color: Color {
        switch self {
        case .nismoCrimson: return Color(red: 224 / 255, green: 58 / 255, blue: 62 / 255)
        case .porscheSilver: return Color(red: 214 / 255, green: 220 / 255, blue: 229 / 255)
        case .glacierBlue: return Color(red: 74 / 255, green: 163 / 255, blue: 255 / 255)
        }
    }
}

public enum AltimaAppearanceMode: String, CaseIterable, Identifiable, Codable {
    case night = "Night"
    case day = "Day"
    case scheduled = "Auto"

    public var id: String { rawValue }
}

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
                background: Color(red: 11 / 255, green: 13 / 255, blue: 16 / 255),
                surface: Color(red: 21 / 255, green: 24 / 255, blue: 30 / 255),
                surfaceElevated: Color(red: 28 / 255, green: 32 / 255, blue: 40 / 255),
                border: Color(red: 38 / 255, green: 43 / 255, blue: 53 / 255),
                primaryText: Color(red: 245 / 255, green: 247 / 255, blue: 250 / 255),
                secondaryText: Color(red: 142 / 255, green: 150 / 255, blue: 164 / 255),
                accent: accentPreset.color,
                isDark: true
            )
        } else {
            return AltimaPalette(
                background: Color(red: 235 / 255, green: 238 / 255, blue: 243 / 255),
                surface: Color(red: 247 / 255, green: 249 / 255, blue: 252 / 255),
                surfaceElevated: Color.white,
                border: Color(red: 205 / 255, green: 212 / 255, blue: 222 / 255),
                primaryText: Color(red: 18 / 255, green: 22 / 255, blue: 28 / 255),
                secondaryText: Color(red: 92 / 255, green: 102 / 255, blue: 118 / 255),
                accent: accentPreset.color,
                isDark: false
            )
        }
    }
}
