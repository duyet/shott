import CoreGraphics

/// How far the canvas zooms: out to the picture at a tenth of its fitted size, and in to 64 times or until one pixel
/// of the picture is 40 points wide, whichever is more. A pinch may pass either end, held back more the further it
/// goes (`rubberBanded`), and settles on the end when the fingers lift (`clamped`).
struct ZoomRange: Equatable {
    static let lowest: CGFloat = 0.1
    /// Past this the math of the pan and the marks loses its precision.
    static let highest: CGFloat = 1024

    let lower: CGFloat
    let upper: CGFloat

    /// `pointsPerPixel` is how many points one pixel of the picture takes at zoom 1.
    init(pointsPerPixel: CGFloat) {
        lower = Self.lowest
        upper = min(max(64, 40 / max(pointsPerPixel, 0.0001)), Self.highest)
    }

    func clamped(_ zoom: CGFloat) -> CGFloat {
        min(max(zoom, lower), upper)
    }

    /// The zoom a pinch shows for the zoom it asks for: the same inside the range, and past an end only a part of
    /// the way, so the end is felt and not hit.
    func rubberBanded(_ zoom: CGFloat) -> CGFloat {
        if zoom < lower { return lower * pow(max(zoom, 0.0001) / lower, 0.35) }
        if zoom > upper { return upper * pow(zoom / upper, 0.35) }
        return zoom
    }
}
