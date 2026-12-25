import CoreGraphics
import Foundation

public struct CoordinateMapper {
    public let containerSize: CGSize
    public let remoteSize: CGSize

    public init(containerSize: CGSize, remoteSize: CGSize) {
        self.containerSize = containerSize
        self.remoteSize = remoteSize
    }

    /// Computes the aspect-fit rectangle where remote video sits inside the container.
    public var activeContentRect: CGRect {
        guard containerSize.width > 0, containerSize.height > 0,
              remoteSize.width > 0, remoteSize.height > 0 else {
            return .zero
        }
        let containerAspect = containerSize.width / containerSize.height
        let remoteAspect = remoteSize.width / remoteSize.height

        if remoteAspect > containerAspect {
            // Letterboxed top and bottom
            let width = containerSize.width
            let height = width / remoteAspect
            let originY = (containerSize.height - height) * 0.5
            return CGRect(x: 0, y: originY, width: width, height: height)
        } else {
            // Pillarboxed left and right
            let height = containerSize.height
            let width = height * remoteAspect
            let originX = (containerSize.width - width) * 0.5
            return CGRect(x: originX, y: 0, width: width, height: height)
        }
    }

    /// Maps a point in the container view to remote pixel coordinates, returning nil if inside letterbox bars.
    public func mapToRemote(_ point: CGPoint) -> CGPoint? {
        let rect = activeContentRect
        guard rect.width > 0, rect.height > 0 else { return nil }
        guard point.x >= rect.minX, point.x <= rect.maxX,
              point.y >= rect.minY, point.y <= rect.maxY else {
            return nil
        }
        let normX = (point.x - rect.minX) / rect.width
        let normY = (point.y - rect.minY) / rect.height
        let clampedX = min(max(normX, 0), 1)
        let clampedY = min(max(normY, 0), 1)
        return CGPoint(
            x: clampedX * remoteSize.width,
            y: clampedY * remoteSize.height
        )
    }

    /// Maps normalized remote coordinates (0...1) back into the container rect.
    public func mapNormalizedToContainer(_ normalized: CGPoint) -> CGPoint {
        let rect = activeContentRect
        return CGPoint(
            x: rect.minX + min(max(normalized.x, 0), 1) * rect.width,
            y: rect.minY + min(max(normalized.y, 0), 1) * rect.height
        )
    }
}
