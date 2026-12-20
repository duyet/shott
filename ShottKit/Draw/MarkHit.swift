import CoreGraphics

/// Whether a point in image pixels hits a line, an arrow or a note, using the geometry each mark is drawn with. `reach`
/// is the finger's margin past the ink in image pixels, already converted from the caller's points on screen.
enum MarkHit {
    static func touches(_ mark: Mark, at point: PixelPoint, reach: Double, shortSide: Double) -> Bool {
        switch mark {
        case .stroke(let stroke):
            touches(stroke, at: point, reach: reach, shortSide: shortSide)
        case .arrow(let arrow):
            touches(arrow, at: point, reach: reach, shortSide: shortSide)
        case .note(let note):
            TextNoteLayout(note, shortSide: shortSide).contains(point.cgPoint, margin: CGFloat(max(reach, 0)))
        }
    }

    /// The drawn Catmull-Rom curve, grown by half its line width and the finger's reach.
    static func touches(_ stroke: Stroke, at point: PixelPoint, reach: Double, shortSide: Double) -> Bool {
        guard !stroke.points.isEmpty else { return false }
        let width = strokeTouchWidth(stroke, shortSide: shortSide, reach: reach)
        let path = StrokeGeometry.path(stroke.points.map(\.cgPoint))
        return path.copy(
            strokingWithWidth: CGFloat(width), lineCap: .round, lineJoin: .round, miterLimit: 10,
            transform: .identity
        ).contains(point.cgPoint)
    }

    /// The drawn curve, as wide as the arrow's head or the finger's reach, whichever is wider.
    static func touches(_ arrow: Arrow, at point: PixelPoint, reach: Double, shortSide: Double) -> Bool {
        let radius = arrowTouchWidth(arrow, shortSide: shortSide, reach: reach) / 2
        return Double(ArrowGeometry.distance(from: point.cgPoint, to: arrow.curve.samples())) <= radius
    }

    /// How wide a stroke's touch target is in image pixels: its drawn width plus the finger's reach on each side.
    static func strokeTouchWidth(_ stroke: Stroke, shortSide: Double, reach: Double) -> Double {
        StrokeGeometry.lineWidth(stroke.kind, width: stroke.width, shortSide: shortSide) + 2 * max(reach, 0)
    }

    /// How wide an arrow's touch target is in image pixels: its drawn head width, or the finger's reach on each side.
    static func arrowTouchWidth(_ arrow: Arrow, shortSide: Double, reach: Double) -> Double {
        let head = ArrowGeometry.lineWidth(arrow.width, shortSide: shortSide) * 2 * Double(ArrowGeometry.headHalfWidth)
        return max(head, 2 * max(reach, 0))
    }
}
