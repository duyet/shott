import CoreGraphics

/// Draws the marks a user adds, markers, pens, arrows then text, in one pass. Marks belong to a screenshot and their
/// points are in its turned frame, but they are not held to it: a point may fall outside the picture, over the
/// backdrop.
enum MarkRenderer {
    /// `image` scaled to `size` with the strokes, the arrows and the text on top. Points are in the turned frame: they
    /// shift by the crop and scale with the picture, and the edge of the bitmap cuts them. A render with no backdrop
    /// and one screenshot is this bitmap, so there a mark past the picture's edge is cut by the canvas edge. `shortSide`
    /// is the short side of the whole turned picture, which sets how thick lines are and how big words are. With
    /// nothing to draw the image comes back untouched, at its own size.
    static func marked(
        _ image: CGImage, strokes: [Stroke], arrows: [Arrow], notes: [TextNote], crop: PixelRect, shortSide: Double,
        size: PixelSize
    ) throws -> CGImage {
        let marks = Marks(strokes: strokes, arrows: arrows, notes: notes)
        guard !marks.isEmpty else { return image }
        let ctx = try makeContext(like: image, size: size)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        // Points have a top-left origin.
        ctx.translateBy(x: 0, y: CGFloat(size.height))
        ctx.scaleBy(x: 1, y: -1)
        let sx = CGFloat(size.width) / CGFloat(max(crop.width, 1))
        let sy = CGFloat(size.height) / CGFloat(max(crop.height, 1))
        draw(
            marks, shortSide: shortSide, scale: Double(min(sx, sy)), rotation: 0,
            place: { CGPoint(x: (CGFloat($0.x) - CGFloat(crop.x)) * sx, y: (CGFloat($0.y) - CGFloat(crop.y)) * sy) },
            in: ctx)
        return try Raster.finish(ctx)
    }

    /// The marks of one screenshot.
    struct Marks {
        var strokes: [Stroke]
        var arrows: [Arrow]
        var notes: [TextNote]

        init(strokes: [Stroke], arrows: [Arrow], notes: [TextNote]) {
            self.strokes = strokes
            self.arrows = arrows
            self.notes = notes.filter { !$0.isBlank }
        }

        init(_ image: ShotImage) { self.init(strokes: image.strokes, arrows: image.arrows, notes: image.texts) }

        var isEmpty: Bool { strokes.isEmpty && arrows.isEmpty && notes.isEmpty }
    }

    /// Draws `marks` into `ctx`, whose space has a top-left origin. `place` takes a point of the turned frame to that
    /// space, `scale` is how many of its pixels one picture pixel spans, and `rotation` is how far `place` turns the
    /// picture, clockwise in radians, so a note's words turn with it. Lines, edges and shadows are sized in the
    /// context's own pixels, never by scaling the context: a shadow ignores the context's scale.
    static func draw(
        _ marks: Marks, shortSide: Double, scale: Double, rotation: Double, place: (PixelPoint) -> CGPoint,
        in ctx: CGContext
    ) {
        // Markers go under pens, so a highlight never dims the ink drawn over it.
        for kind in [StrokeKind.marker, .pen] {
            for stroke in marks.strokes where stroke.kind == kind {
                let width = StrokeGeometry.lineWidth(kind, width: stroke.width, shortSide: shortSide) * scale
                StrokeRenderer.draw(
                    kind, points: stroke.points.map(place), lineWidth: CGFloat(width), tint: stroke.tint, in: ctx)
            }
        }
        for arrow in marks.arrows {
            let curve = ArrowGeometry.Curve(
                start: place(arrow.start), through: place(arrow.control), end: place(arrow.end))
            let width = CGFloat(ArrowGeometry.lineWidth(arrow.width, shortSide: shortSide) * scale)
            ArrowRenderer.draw(
                arrow.style, curve: curve, lineWidth: width, tint: arrow.tint, edge: arrow.edge, in: ctx)
        }
        // A note is laid out at the size it is drawn, so its edge and shadow are in output pixels.
        for note in marks.notes {
            var placed = note
            placed.center = PixelPoint(place(note.center))
            placed.rotation = note.rotation + rotation
            TextNoteRenderer.draw(placed, shortSide: shortSide * scale, in: ctx)
        }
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
