import CoreGraphics

struct ZoomRange: Equatable {
    static let lowest: CGFloat = 0.1
    /// Past this the math of the pan and the marks loses its precision.
    static let highest: CGFloat = 1024

    let lower: CGFloat
    let upper: CGFloat

    init(pointsPerPixel: CGFloat) {
        lower = Self.lowest
        upper = min(max(64, 40 / max(pointsPerPixel, 0.0001)), Self.highest)
    }

    func clamped(_ zoom: CGFloat) -> CGFloat {
        min(max(zoom, lower), upper)
    }

    func rubberBanded(_ zoom: CGFloat) -> CGFloat {
        if zoom < lower { return lower * pow(max(zoom, 0.0001) / lower, 0.35) }
        if zoom > upper { return upper * pow(zoom / upper, 0.35) }
        return zoom
    }
}
