import SwiftUI

public struct OEMCard<Content: View>: View {
    public let palette: AltimaPalette
    public var padding: CGFloat = 14
    public var cornerRadius: CGFloat = 12
    public let content: () -> Content

    public init(
        palette: AltimaPalette,
        padding: CGFloat = 14,
        cornerRadius: CGFloat = 12,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.palette = palette
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.content = content
    }

    public var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(palette.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(palette.border, lineWidth: 1)
                    )
            )
    }
}

public struct OEMStatusPill: View {
    public let icon: String
    public let text: String
    public let tint: Color
    public let palette: AltimaPalette

    public var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(palette.surfaceElevated)
                .overlay(Capsule().strokeBorder(palette.border, lineWidth: 1))
        )
    }
}

public struct UltraDimOverlay: View {
    public let dimLevel: Double // 0.0 to 0.78

    public var body: some View {
        if dimLevel > 0.01 {
            Color.black
                .opacity(min(max(dimLevel, 0), 0.78))
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}
