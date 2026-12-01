import CoreGraphics

/// Maps a drag on the displayed image to source pixels and back. Kept free of views so it can be tested directly.
/// The image on screen is the crop, drawn at `displaySize`, so a point scales by crop over display and shifts by
/// the crop origin. Zoom never enters: the drag is measured in the image's own space, before any scale.
enum SelectionGeometry {
    /// Drags smaller than this many source pixels on a side count as a tap.
    static let minimumSide = 6

    static func pixelPoint(_ point: CGPoint, displaySize: CGSize, crop: PixelRect) -> CGPoint {
        guard displaySize.width > 0, displaySize.height > 0 else { return .zero }
        return CGPoint(
            x: CGFloat(crop.x) + point.x / displaySize.width * CGFloat(crop.width),
            y: CGFloat(crop.y) + point.y / displaySize.height * CGFloat(crop.height))
    }

    /// The pixel rect spanned by two display points, clamped to the crop. Nil when it is too small to be a drag.
    static func pixelRect(from start: CGPoint, to end: CGPoint, displaySize: CGSize, crop: PixelRect) -> PixelRect? {
        let a = pixelPoint(start, displaySize: displaySize, crop: crop)
        let b = pixelPoint(end, displaySize: displaySize, crop: crop)
        let spanned = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        let clipped = spanned.intersection(crop.cgRect)
        guard !clipped.isNull else { return nil }
        let x0 = Int(clipped.minX.rounded(.down))
        let y0 = Int(clipped.minY.rounded(.down))
        let x1 = Int(clipped.maxX.rounded(.up))
        let y1 = Int(clipped.maxY.rounded(.up))
        guard x1 - x0 >= minimumSide, y1 - y0 >= minimumSide else { return nil }
        return PixelRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// Where a source rect sits on the displayed image.
    static func displayRect(_ rect: PixelRect, displaySize: CGSize, crop: PixelRect) -> CGRect {
        guard crop.width > 0, crop.height > 0 else { return .zero }
        let kx = displaySize.width / CGFloat(crop.width)
        let ky = displaySize.height / CGFloat(crop.height)
        return CGRect(
            x: CGFloat(rect.x - crop.x) * kx, y: CGFloat(rect.y - crop.y) * ky,
            width: CGFloat(rect.width) * kx, height: CGFloat(rect.height) * ky)
    }
}
