import CoreGraphics

/// Draws the marks a user adds over the shot, markers, pens, arrows then text, in one pass over one bitmap.
enum MarkRenderer {
    /// `image` scaled to `size` with the strokes, the arrows and the text on top. Points are in the turned frame: they shift by
    /// the crop and scale with the picture, and the edge of the bitmap clips them as the crop does. `shortSide` is
    /// the short side of the whole turned picture, which sets how thick lines are and how big words are. With
    /// nothing to draw the image comes back untouched, at its own size.
    static func marked(
        _ image: CGImage, strokes: [Stroke], arrows: [Arrow], notes: [TextNote], crop: PixelRect, shortSide: Double,
        size: PixelSize
    ) throws -> CGImage {
        let notes = notes.filter { !$0.isBlank }
        guard !strokes.isEmpty || !arrows.isEmpty || !notes.isEmpty else { return image }
        let ctx = try makeContext(like: image, size: size)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        // Points have a top-left origin.
        ctx.translateBy(x: 0, y: CGFloat(size.height))
        ctx.scaleBy(x: 1, y: -1)
        let sx = CGFloat(size.width) / CGFloat(max(crop.width, 1))
        let sy = CGFloat(size.height) / CGFloat(max(crop.height, 1))
        func place(_ point: PixelPoint) -> CGPoint {
            CGPoint(x: (CGFloat(point.x) - CGFloat(crop.x)) * sx, y: (CGFloat(point.y) - CGFloat(crop.y)) * sy)
        }
        // Markers go under pens, so a highlight never dims the ink drawn over it.
        for kind in [StrokeKind.marker, .pen] {
            for stroke in strokes where stroke.kind == kind {
                let width = StrokeGeometry.lineWidth(kind, width: stroke.width, shortSide: shortSide) * min(sx, sy)
                StrokeRenderer.draw(
                    kind, points: stroke.points.map(place), lineWidth: CGFloat(width), tint: stroke.tint, in: ctx)
            }
        }
        for arrow in arrows {
            let curve = ArrowGeometry.Curve(
                start: place(arrow.start), through: place(arrow.control), end: place(arrow.end))
            let width = CGFloat(ArrowGeometry.lineWidth(arrow.width, shortSide: shortSide)) * min(sx, sy)
            ArrowRenderer.draw(arrow.style, curve: curve, lineWidth: width, tint: arrow.tint, in: ctx)
        }
        // A note is laid out at the size it is drawn, so its edge and shadow are in output pixels.
        for note in notes {
            var placed = note
            placed.center = PixelPoint(place(note.center))
            TextNoteRenderer.draw(placed, shortSide: shortSide * Double(min(sx, sy)), in: ctx)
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
}
