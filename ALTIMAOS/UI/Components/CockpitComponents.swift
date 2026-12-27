import SwiftUI

struct CockpitHeading: View {
    let title: String
    let detail: String?
    let icon: String
    let palette: AltimaPalette

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(palette.accent)
                .frame(width: 56, height: 56)
                .background(palette.surfaceElevated, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.largeTitle.weight(.semibold)).accessibilityAddTraits(.isHeader)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(palette.secondaryText) }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(palette.primaryText)
    }
}

struct CockpitButtonStyle: ButtonStyle {
    let palette: AltimaPalette
    var primary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .foregroundStyle(primary && palette.accentNeedsDarkText ? Color.black : primary ? Color.white : palette.primaryText)
            .background(primary ? palette.accent : palette.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.76 : 1)
    }
}

extension AltimaPalette {
    var accentNeedsDarkText: Bool {
        // The three presets use fixed colors. Amber and titanium need dark ink.
        accent == AltimaAccentPreset.signalAmber.color || accent == AltimaAccentPreset.porscheSilver.color
    }
}

extension AppEnvironment {
    func translated(_ arabic: String, _ english: String) -> String {
        language == .arabic ? arabic : english
    }
}
