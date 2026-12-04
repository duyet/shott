import CoreGraphics

/// Draws arrows with CoreGraphics. Preview and export both get them from `Renderer.render`, so they cannot drift.
enum ArrowRenderer {
    /// `image` scaled to `size` with the arrows on top. Arrow points are in the turned frame: they shift by the
    /// crop and scale with the picture, and the edge of the bitmap clips them as the crop does. `shortSide` is the
    /// short side of the whole turned picture, which sets how thick the lines are. With no arrows the image comes
    /// back untouched, at its own size.
    static func marked(
        _ image: CGImage, with arrows: [Arrow], crop: PixelRect, shortSide: Double, size: PixelSize
    ) throws -> CGImage {
        guard !arrows.isEmpty else { return image }
        let ctx = try makeContext(like: image, size: size)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        // Arrow points have a top-left origin.
        ctx.translateBy(x: 0, y: CGFloat(size.height))
        ctx.scaleBy(x: 1, y: -1)
        let sx = CGFloat(size.width) / CGFloat(max(crop.width, 1))
        let sy = CGFloat(size.height) / CGFloat(max(crop.height, 1))
        let originX = CGFloat(crop.x)
        let originY = CGFloat(crop.y)
        for arrow in arrows {
            let points = [arrow.start, arrow.control, arrow.end].map { point in
                CGPoint(x: (CGFloat(point.x) - originX) * sx, y: (CGFloat(point.y) - originY) * sy)
            }
            let curve = ArrowGeometry.Curve(start: points[0], through: points[1], end: points[2])
            let width = CGFloat(ArrowGeometry.lineWidth(arrow.width, shortSide: shortSide)) * min(sx, sy)
            draw(arrow.style, curve: curve, lineWidth: width, tint: arrow.tint, in: ctx)
        }
        return try Raster.finish(ctx)
    }

    /// A wide-color shot keeps its color space, as it does through a redaction.
    private static func makeContext(like image: CGImage, size: PixelSize) throws -> CGContext {
        if let space = image.colorSpace, space.model == .rgb, space.name != Raster.srgb.name,
            let ctx = CGContext(
                data: nil, width: size.width, height: size.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        {
            ctx.interpolationQuality = .high
            return ctx
        }
        return try Raster.makeContext(width: size.width, height: size.height)
    }

    /// One arrow in the context's own space, y down. Under the tint goes an edge in a contrasting color and a soft
    /// shadow, so the arrow reads on a light screenshot and on a dark one.
    static func draw(
        _ style: ArrowStyle, curve: ArrowGeometry.Curve, lineWidth: CGFloat, tint: RedactTint, in ctx: CGContext
    ) {
        guard let shape = ArrowGeometry.shape(style, curve: curve, lineWidth: lineWidth) else { return }
        let edge = color(contrast(of: tint.rgb))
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
        ctx.setStrokeColor(edge)
        ctx.setFillColor(edge)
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
        let r = Double((rgb >> 16) & 0xFF) / 255
        let g = Double((rgb >> 8) & 0xFF) / 255
        let b = Double(rgb & 0xFF) / 255
        return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.75 ? 0x1C1C1E : 0xFFFFFF
    }

    private static func color(_ rgb: UInt32) -> CGColor {
        CGColor(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
