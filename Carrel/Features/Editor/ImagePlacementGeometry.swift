import CoreGraphics
import NotebookDomain

/// Where images lie on a page, as they are turned, and how a new or edited image is fitted to the page. Everything is
/// in page points, with y growing downwards.
enum ImagePlacementGeometry {
    /// Neither side of an image gets shorter than this, so it can still be touched to select it.
    static let minimumSide: Double = 24
    /// How close to a quarter turn, in radians, a rotation snaps to it: about 5°.
    static let rotationSnap: Double = .pi / 36

    /// `point` relative to the center of `frame`, turned back by `rotation`, so the image's edges are axis-aligned.
    static func localPoint(_ point: CGPoint, in frame: PageRect, rotation: Double) -> CGPoint {
        let dx = point.x - frame.center.x
        let dy = point.y - frame.center.y
        let cosine = cos(-rotation)
        let sine = sin(-rotation)
        return CGPoint(x: dx * cosine - dy * sine, y: dx * sine + dy * cosine)
    }

    /// Whether `point` lies on the image as it is turned on the page, or within `outset` of it.
    static func contains(_ point: CGPoint, in frame: PageRect, rotation: Double, outset: CGFloat = 0) -> Bool {
        let local = localPoint(point, in: frame, rotation: rotation)
        return abs(local.x) <= frame.width / 2 + outset && abs(local.y) <= frame.height / 2 + outset
    }

    /// The image on top under `point`: a later placement covers an earlier one.
    static func placement(at point: CGPoint, among placements: [ImagePlacement]) -> ImagePlacement? {
        placements.last { contains(point, in: $0.frame, rotation: $0.rotation) }
    }

    /// The corners of the image as it is turned on the page, clockwise from the top left.
    static func corners(of frame: PageRect, rotation: Double) -> [CGPoint] {
        let center = frame.center
        let cosine = cos(rotation)
        let sine = sin(rotation)
        let halfWidth = frame.width / 2
        let halfHeight = frame.height / 2
        return [(-halfWidth, -halfHeight), (halfWidth, -halfHeight), (halfWidth, halfHeight), (-halfWidth, halfHeight)]
            .map { x, y in
                CGPoint(x: center.x + x * cosine - y * sine, y: center.y + x * sine + y * cosine)
            }
    }

    /// A new image at `center`: as large as its pixels, but no larger than half the page in either direction, and
    /// never off the page.
    static func initialFrame(pixelWidth: Int, pixelHeight: Int, pageSize: PageSize, center: CGPoint) -> PageRect {
        let aspectRatio = Double(max(pixelWidth, 1)) / Double(max(pixelHeight, 1))
        var width = min(pageSize.width / 2, Double(max(pixelWidth, 1)))
        var height = width / aspectRatio
        if height > pageSize.height / 2 {
            height = pageSize.height / 2
            width = height * aspectRatio
        }
        width = max(width, minimumSide)
        height = max(height, minimumSide)
        let frame = PageRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
        return clamped(frame, to: pageSize)
    }

    /// Moves `frame` so that its center stays on the page; a part of the image may hang over the edge, as on paper.
    static func clamped(_ frame: PageRect, to pageSize: PageSize) -> PageRect {
        let center = CGPoint(
            x: min(max(frame.center.x, 0), pageSize.width),
            y: min(max(frame.center.y, 0), pageSize.height)
        )
        return PageRect(
            x: center.x - frame.width / 2,
            y: center.y - frame.height / 2,
            width: frame.width,
            height: frame.height
        )
    }

    /// `frame` scaled by `factor` around its center, keeping its proportions, within the smallest size and twice the
    /// longer side of the page.
    static func scaled(_ frame: PageRect, by factor: Double, pageSize: PageSize) -> PageRect {
        let shorter = min(frame.width, frame.height)
        let longer = max(frame.width, frame.height)
        let limited = min(max(factor, minimumSide / shorter), 2 * max(pageSize.width, pageSize.height) / longer)
        let width = frame.width * limited
        let height = frame.height * limited
        return PageRect(
            x: frame.center.x - width / 2,
            y: frame.center.y - height / 2,
            width: width,
            height: height
        )
    }

    /// `rotation` snapped to the nearest quarter turn when it is close, and whether it snapped.
    static func snapped(rotation: Double) -> (rotation: Double, didSnap: Bool) {
        let quarter = Double.pi / 2
        let nearest = (rotation / quarter).rounded() * quarter
        guard abs(rotation - nearest) <= rotationSnap else {
            return (rotation, false)
        }
        return (nearest, true)
    }

    /// `frame` with its center snapped to the middle of the page, horizontally or vertically, when it is within
    /// `tolerance`, and whether it snapped.
    static func snapped(
        _ frame: PageRect,
        to pageSize: PageSize,
        tolerance: Double
    ) -> (frame: PageRect, didSnap: Bool) {
        var center = frame.center
        var didSnap = false
        if abs(center.x - pageSize.width / 2) <= tolerance {
            center.x = pageSize.width / 2
            didSnap = true
        }
        if abs(center.y - pageSize.height / 2) <= tolerance {
            center.y = pageSize.height / 2
            didSnap = true
        }
        let snapped = PageRect(
            x: center.x - frame.width / 2,
            y: center.y - frame.height / 2,
            width: frame.width,
            height: frame.height
        )
        return (snapped, didSnap)
    }
}
