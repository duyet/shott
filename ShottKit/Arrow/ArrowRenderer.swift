import CoreGraphics

/// Draws arrows with CoreGraphics. Preview and export both get them from `Renderer.render`, so they cannot drift.
enum ArrowRenderer {
    /// One arrow in the context's own space, y down. Under the tint goes an edge and a soft shadow, so the arrow
    /// reads on a light screenshot and on a dark one. The edge is `edge` when it is set, else a contrasting color.
    static func draw(
        _ style: ArrowStyle, curve: ArrowGeometry.Curve, lineWidth: CGFloat, tint: RedactTint,
        edge: RedactTint? = nil, in ctx: CGContext
    ) {
        guard let shape = ArrowGeometry.shape(style, curve: curve, lineWidth: lineWidth) else { return }
        let edgeColor = color(edge?.rgb ?? contrast(of: tint.rgb))
        let halo = max(shape.width * 0.14, 1)
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        // Shadows ignore the flip: in a bitmap a negative height falls down the picture.
        ctx.setShadow(
            offset: CGSize(width: 0, height: -shape.width * 0.12), blur: shape.width * 0.5,
            color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.3))
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.addPath(shape.path)
        ctx.setStrokeColor(edgeColor)
        ctx.setFillColor(edgeColor)
        ctx.setLineWidth(shape.strokeWidth + 2 * halo)
        ctx.drawPath(using: shape.isClosed ? .fillStroke : .stroke)
        ctx.endTransparencyLayer()
        ctx.restoreGState()
        paint(shape, style: style, color: color(tint.rgb), in: ctx)
    }

    /// The arrow alone in one color, with no edge or shadow: the outline style keeps its inside clear. The style
    /// buttons draw their icons with it, so each shows the real shape.
    static func paint(_ shape: ArrowGeometry.Shape, style: ArrowStyle, color: CGColor, in ctx: CGContext) {
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(shape.path)
        ctx.setStrokeColor(color)
        ctx.setFillColor(color)
        ctx.setLineWidth(shape.strokeWidth)
        ctx.drawPath(using: style == .bold ? .fillStroke : .stroke)
        ctx.restoreGState()
    }

    /// White under most colors, and ink under a color too light to show on white.
    static func contrast(of rgb: UInt32) -> UInt32 {
        luminance(of: rgb) > 0.75 ? 0x1C1C1E : 0xFFFFFF
    }

    /// How light a color looks, 0...1.
    static func luminance(of rgb: UInt32) -> Double {
        let r = Double((rgb >> 16) & 0xFF) / 255
        let g = Double((rgb >> 8) & 0xFF) / 255
        let b = Double(rgb & 0xFF) / 255
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    private static func color(_ rgb: UInt32) -> CGColor {
        CGColor(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
