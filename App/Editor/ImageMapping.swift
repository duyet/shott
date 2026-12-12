import CoreGraphics

struct ImageMapping: Equatable {
    let imageFrame: CGRect
    let crop: PixelRect

    var scale: CGFloat { imageFrame.width / CGFloat(max(crop.width, 1)) }

    func pixel(_ point: CGPoint) -> CGPoint {
        let local = CGPoint(x: point.x - imageFrame.minX, y: point.y - imageFrame.minY)
        return SelectionGeometry.pixelPoint(local, displaySize: imageFrame.size, crop: crop)
    }

    func display(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: imageFrame.minX + (point.x - CGFloat(crop.x)) * scale,
            y: imageFrame.minY + (point.y - CGFloat(crop.y)) * scale)
    }
}
