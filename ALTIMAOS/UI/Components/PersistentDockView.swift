import SwiftUI

/// Machined 62pt Full-Width Bottom Horizontal Switchgear Rail (frees 100% of 1080pt iPad width).
public struct PersistentDockView: View {
    @Binding var selectedSection: AppSection
    let palette: AltimaPalette
    let l10n: L10n

    private let railSections: [AppSection] = [
        .home, .cinema, .music, .performance, .connections, .diagnostics, .settings
    ]

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(railSections) { section in
                railButton(for: section)
            }
        }
        .frame(height: 62)
        .frame(maxWidth: .infinity)
        .background(palette.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.border).frame(height: 0.75)
        }
    }

    private func railButton(for section: AppSection) -> some View {
        let isActive = selectedSection == section || (section == .home && selectedSection == .navigation)
        return Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                selectedSection = section
            }
        } label: {
            VStack(spacing: 4) {
                Rectangle()
                    .fill(isActive ? palette.accent : Color.clear)
                    .frame(width: 28, height: 2)
                Spacer(minLength: 2)
                Image(systemName: section == .home ? "map.fill" : section.iconName)
                    .font(.system(size: 18, weight: isActive ? .bold : .medium))
                    .foregroundStyle(isActive ? palette.primaryText : palette.secondaryText)
                Text(shortLabel(for: section))
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.6)
                    .foregroundStyle(isActive ? palette.primaryText : palette.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(l10n.label(for: section))
    }

    private func shortLabel(for section: AppSection) -> String {
        switch section {
        case .home: return l10n.lang == .arabic ? "الخريطة" : "MAP"
        case .cinema: return l10n.lang == .arabic ? "سينما" : "CINEMA"
        case .music: return l10n.lang == .arabic ? "صوت" : "AUDIO"
        case .performance: return l10n.lang == .arabic ? "HUD" : "HUD"
        case .connections: return l10n.lang == .arabic ? "الربط" : "LINK"
        case .diagnostics: return l10n.lang == .arabic ? "تشخيص" : "DIAG"
        case .settings: return l10n.lang == .arabic ? "إعدادات" : "SETUP"
        default: return l10n.label(for: section).uppercased()
        }
    }
}
