import CoreGraphics

/// Draws free strokes with CoreGraphics. Preview and export both get them from `Renderer.render`, so they cannot
/// drift.
enum StrokeRenderer {
    /// How much of a marker's color covers what is under it.
    static let markerAlpha: CGFloat = 0.4

    /// One stroke in the context's own space, y down, through `points` already placed in that space. A pen is opaque
    /// ink with round ends. A marker is see-through with square ends and multiplies with what is under it, so dark
    /// words under it stay dark and readable.
    static func draw(_ kind: StrokeKind, points: [CGPoint], lineWidth: CGFloat, tint: RedactTint, in ctx: CGContext) {
        guard !points.isEmpty else { return }
        ctx.saveGState()
        ctx.addPath(StrokeGeometry.path(points))
        ctx.setLineWidth(lineWidth)
        ctx.setLineJoin(.round)
        switch kind {
        case .pen:
            ctx.setLineCap(.round)
            ctx.setStrokeColor(color(tint.rgb, alpha: 1))
        case .marker:
            ctx.setLineCap(.square)
            ctx.setBlendMode(.multiply)
            ctx.setStrokeColor(color(tint.rgb, alpha: markerAlpha))
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func color(_ rgb: UInt32, alpha: CGFloat) -> CGColor {
        CGColor(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
    }
}
