import CoreGraphics

/// Maps a drag on the displayed image to source pixels and back. Kept free of views so it can be tested directly.
/// The image on screen is the crop, drawn at `displaySize`, so a point scales by crop over display and shifts by
/// the crop origin. Zoom never enters the mapping: the drag is measured in the image's own space, before any scale.
/// Only the touch slop and the reach of a handle are screen distances, so they take the zoom.
enum SelectionGeometry {
    /// Drags smaller than this many source pixels on a side count as a tap.
    static let minimumSide = 6

    /// A press that moved less than this many screen points is a tap, at any zoom and any image size.
    static let tapSlop: CGFloat = 10

    /// `translation` is in the overlay's own unscaled space, so it is multiplied by the zoom to get screen points.
    static func isTap(_ translation: CGSize, zoom: CGFloat) -> Bool {
        hypot(translation.width, translation.height) * zoom < tapSlop
    }

    private static let barGap: CGFloat = 12
    private static let barEdge: CGFloat = 8
    /// The bar's grab handle sits across its top edge, so the bar keeps this much room above it.
    private static let barHandleRoom: CGFloat = 12

    /// Where the picked box's bar is centered: just above the box, or just below when there is no room above, or on
    /// the side with more room when it fits neither. `offset` is where the user dragged it. The whole bar stays inside
    /// `area`, and one that is larger than `area` is centered.
    static func barCenter(box: CGRect, bar: CGSize, area: CGSize, offset: CGSize = .zero) -> CGPoint {
        let half = CGSize(width: bar.width / 2, height: bar.height / 2)
        let top = barEdge + barHandleRoom
        let roomAbove = box.minY - barGap - top
        let roomBelow = area.height - barEdge - (box.maxY + barGap)
        let above = roomAbove >= bar.height || (roomBelow < bar.height && roomAbove >= roomBelow)
        let y = above ? box.minY - barGap - half.height : box.maxY + barGap + half.height
        return CGPoint(
            x: fit(box.midX + offset.width, low: half.width + barEdge, high: area.width - half.width - barEdge),
            y: fit(y + offset.height, low: half.height + top, high: area.height - half.height - barEdge))
    }

    private static func fit(_ value: CGFloat, low: CGFloat, high: CGFloat) -> CGFloat {
        low > high ? (low + high) / 2 : min(max(value, low), high)
    }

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

    /// Where the cropped screenshot sits inside a displayed render of `displaySize` points. With a backdrop, the
    /// render is the whole canvas and the screenshot is `layout.imageRect` of it. Without one, it fills the render.
    static func imageFrame(canvas: PixelSize, imageRect: CGRect, displaySize: CGSize) -> CGRect {
        guard canvas.width > 0, canvas.height > 0 else { return CGRect(origin: .zero, size: displaySize) }
        let kx = displaySize.width / CGFloat(canvas.width)
        let ky = displaySize.height / CGFloat(canvas.height)
        return CGRect(
            x: imageRect.minX * kx, y: imageRect.minY * ky, width: imageRect.width * kx,
            height: imageRect.height * ky)
    }

    /// The corner of `frame` within `reach` points of `point`, if any.
    static func corner(near point: CGPoint, of frame: CGRect, reach: CGFloat) -> CropHandle? {
        let corners = CropHandle.corners.map { ($0, $0.point(in: frame)) }
        let near = corners.filter { abs($0.1.x - point.x) <= reach && abs($0.1.y - point.y) <= reach }
        func distance(_ corner: CGPoint) -> CGFloat {
            (corner.x - point.x) * (corner.x - point.x) + (corner.y - point.y) * (corner.y - point.y)
        }
        return near.min { distance($0.1) < distance($1.1) }?.0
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
