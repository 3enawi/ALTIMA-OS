import SwiftUI

public struct PersistentDockView: View {
    @Binding var selectedSection: AppSection
    let palette: AltimaPalette
    let l10n: L10n

    private let primarySections: [AppSection] = [
        .home, .navigation, .performance, .cinema, .music, .connections, .remote
    ]
    private let bottomSections: [AppSection] = [
        .diagnostics, .settings
    ]

    public var body: some View {
        VStack(spacing: 8) {
            ForEach(primarySections) { section in
                dockButton(for: section)
            }
            Spacer()
            ForEach(bottomSections) { section in
                dockButton(for: section)
            }
        }
        .padding(.vertical, 14)
        .frame(width: 78)
        .background(palette.surface)
        .overlay(alignment: .trailing) {
            Rectangle().fill(palette.border).frame(width: 1)
        }
    }

    private func dockButton(for section: AppSection) -> some View {
        let isActive = selectedSection == section
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                selectedSection = section
            }
        } label: {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isActive ? palette.surfaceElevated : Color.clear)
                    .frame(width: 58, height: 54)
                if isActive {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(palette.accent)
                        .frame(width: 3.5, height: 28)
                        .offset(x: -7)
                }
                Image(systemName: section.iconName)
                    .font(.system(size: 21, weight: isActive ? .bold : .medium))
                    .foregroundStyle(isActive ? palette.primaryText : palette.secondaryText)
                    .frame(width: 58, height: 54)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(l10n.label(for: section))
    }
}
