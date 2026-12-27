import SwiftUI
import UIKit

struct RemoteTouchpad: View {
    let enabled: Bool
    let canFillVideo: Bool
    let isPlaying: Bool
    let onTogglePlayback: () -> Void
    let onSeek: (Double) -> Void
    let onVolume: (Double) -> Void
    let onToggleFill: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Touchpad").font(.headline)
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color(red: 0.10, green: 0.12, blue: 0.15))
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(.white.opacity(0.13))
                VStack(spacing: 9) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 23, weight: .medium))
                    Text(enabled ? "Tap to play or pause" : "Play something on the iPad")
                        .font(.subheadline)
                    if enabled {
                        Text(canFillVideo ? "Double-tap to fit or fill video" : "Swipe to seek or adjust volume")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .allowsHitTesting(false)
            }
            .frame(height: 132)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 18).onEnded { handleSwipe($0.translation) },
                including: enabled ? .all : .none
            )
            .gesture(
                TapGesture(count: 2).exclusively(before: TapGesture()).onEnded { tap in
                    switch tap {
                    case .first:
                        if canFillVideo { perform(onToggleFill) }
                    case .second:
                        perform(onTogglePlayback)
                    }
                },
                including: enabled ? .all : .none
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Playback touchpad")
            .accessibilityHint("Swipe sideways to seek or vertically to change volume")
            .accessibilityAction { perform(onTogglePlayback) }
            .opacity(enabled ? 1 : 0.6)
            if enabled {
                HStack {
                    Label("Seek", systemImage: "arrow.left.and.right")
                    Spacer()
                    Label("Volume", systemImage: "arrow.up.and.down")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            }
        }
    }

    private func handleSwipe(_ translation: CGSize) {
        if abs(translation.width) >= abs(translation.height) {
            let seconds = Double(min(60, max(10, (abs(translation.width) / 32).rounded() * 10)))
            perform { onSeek(translation.width > 0 ? seconds : -seconds) }
        } else {
            let volume = Double(min(0.35, max(0.05, abs(translation.height) / 280)))
            perform { onVolume(translation.height < 0 ? volume : -volume) }
        }
    }

    private func perform(_ action: () -> Void) {
        guard enabled else { return }
        action()
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
