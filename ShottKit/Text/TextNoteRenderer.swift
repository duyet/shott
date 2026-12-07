import CoreGraphics
import CoreText

/// Draws text notes with CoreText. Preview and export both get them from `Renderer.render`, so they cannot drift.
enum TextNoteRenderer {
    /// One note in the context's own space, which is picture pixels with y down. `shortSide` is the short side of
    /// the picture in that space, which sets how big the words are. A blank note draws nothing.
    static func draw(_ note: TextNote, shortSide: Double, in ctx: CGContext) {
        guard !note.isBlank else { return }
        let layout = TextNoteLayout(note, shortSide: shortSide)
        let size = layout.fontSize
        let tint = note.tint.rgb
        ctx.saveGState()
        ctx.concatenate(layout.transform)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        switch note.style {
        case .label:
            withShadow(size, in: ctx) {
                ctx.addPath(
                    CGPath(
                        roundedRect: layout.box, cornerWidth: layout.cornerRadius, cornerHeight: layout.cornerRadius,
                        transform: nil))
                ctx.setFillColor(color(tint))
                ctx.fillPath()
            }
            words(layout, color: color(ArrowRenderer.contrast(of: tint)), in: ctx)
        case .plain:
            withShadow(size, in: ctx) {
                edge(layout, width: size * 0.14, color: color(ArrowRenderer.contrast(of: tint)), in: ctx)
            }
            words(layout, color: color(tint), in: ctx)
        case .outline:
            withShadow(size, in: ctx) {
                edge(layout, width: size * 0.28, color: color(ArrowRenderer.contrast(of: tint)), in: ctx)
            }
            words(layout, color: color(tint), in: ctx)
        case .highlight:
            for line in layout.lines where !line.band.isEmpty {
                let radius = min(size * 0.12, line.band.height / 2)
                ctx.addPath(CGPath(roundedRect: line.band, cornerWidth: radius, cornerHeight: radius, transform: nil))
            }
            ctx.setFillColor(color(tint, alpha: 0.45))
            ctx.fillPath()
            words(layout, color: color(highlightInk(on: tint)), in: ctx)
        }
        ctx.restoreGState()
    }

    /// Ink words on a highlight, and white ones on a band too dark for ink.
    static func highlightInk(on rgb: UInt32) -> UInt32 {
        ArrowRenderer.luminance(of: rgb) < 0.3 ? 0xFFFFFF : 0x1C1C1E
    }

    /// The words, filled. CoreText draws them, so emoji keep their colors.
    private static func words(_ layout: TextNoteLayout, color: CGColor, in ctx: CGContext) {
        ctx.saveGState()
        // The space is y down, and glyphs are drawn y up.
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.setFillColor(color)
        for line in layout.lines {
            ctx.textPosition = line.origin
            CTLineDraw(line.line, ctx)
        }
        ctx.restoreGState()
    }

    /// A contrasting edge around the letters, `width` pixels across, so the words read on light and dark shots.
    private static func edge(_ layout: TextNoteLayout, width: CGFloat, color: CGColor, in ctx: CGContext) {
        ctx.addPath(layout.glyphPath)
        ctx.setStrokeColor(color)
        ctx.setFillColor(color)
        ctx.setLineWidth(width)
        ctx.drawPath(using: .fillStroke)
    }

    /// A soft shadow under what `draw` paints, as one layer so overlapping parts do not darken it twice.
    private static func withShadow(_ size: CGFloat, in ctx: CGContext, draw: () -> Void) {
        ctx.saveGState()
        // Shadows ignore the flip and the turn: in a bitmap a negative height falls down the picture.
        ctx.setShadow(
            offset: CGSize(width: 0, height: -size * 0.05), blur: size * 0.25,
            color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.3))
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        draw()
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    private static func color(_ rgb: UInt32, alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
    }
}
