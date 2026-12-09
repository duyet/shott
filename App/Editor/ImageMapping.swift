import CoreGraphics

/// Maps between a screenshot's turned-frame pixels and its place on the displayed image. The touch overlays
/// (lines, arrows, notes) each used to carry their own copy of this math; they share this one so a fix here reaches
/// all of them.
struct ImageMapping: Equatable {
    /// Where the cropped screenshot sits in the render, in the overlay's points.
    let imageFrame: CGRect
    /// The screenshot's effective crop, in its turned frame.
    let crop: PixelRect

    /// Display points per image pixel.
    var scale: CGFloat { imageFrame.width / CGFloat(max(crop.width, 1)) }

    /// A point of the overlay's space to picture pixels.
    func pixel(_ point: CGPoint) -> CGPoint {
        let local = CGPoint(x: point.x - imageFrame.minX, y: point.y - imageFrame.minY)
        return SelectionGeometry.pixelPoint(local, displaySize: imageFrame.size, crop: crop)
    }

    /// A point of the turned frame to the overlay's space.
    func display(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: imageFrame.minX + (point.x - CGFloat(crop.x)) * scale,
            y: imageFrame.minY + (point.y - CGFloat(crop.y)) * scale)
    }
}
