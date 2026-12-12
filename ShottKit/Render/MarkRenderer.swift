import CoreGraphics

/// Draws the marks a user adds, lines, arrows and text, bottom to top in one pass (`ShotImage.marks`). Marks belong to
/// a screenshot and their points are in its turned frame, but they are not held to it: a point may fall outside the
/// picture, over the backdrop.
enum MarkRenderer {
    /// `image` scaled to `size` with `marks` on top, in their order. Points are in the turned frame: they shift by the
    /// crop and scale with the picture, and the edge of the bitmap cuts them. A render with no backdrop and one
    /// screenshot is this bitmap, so there a mark past the picture's edge is cut by the canvas edge. `shortSide` is the
    /// short side of the whole turned picture, which sets how thick lines are and how big words are. With nothing to
    /// draw the image comes back untouched, at its own size.
    static func marked(
        _ image: CGImage, marks: [Mark], crop: PixelRect, shortSide: Double, size: PixelSize
    ) throws -> CGImage {
        guard marks.contains(where: drawsSomething) else { return image }
        let ctx = try makeContext(like: image, size: size)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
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

    /// A note with no words draws nothing.
    static func drawsSomething(_ mark: Mark) -> Bool {
        guard case .note(let note) = mark else { return true }
        return !note.isBlank
    }

    /// Draws `marks`, first to last, into `ctx`, whose space has a top-left origin. `place` takes a point of the turned
    /// frame to that space, `scale` is how many of its pixels one picture pixel spans, and `rotation` is how far
    /// `place` turns the picture, clockwise in radians, so a note's words turn with it. Lines, edges and shadows are
    /// sized in the context's own pixels, never by scaling the context: a shadow ignores the context's scale.
    static func draw(
        _ marks: [Mark], shortSide: Double, scale: Double, rotation: Double, place: (PixelPoint) -> CGPoint,
        in ctx: CGContext
    ) {
        for mark in marks where drawsSomething(mark) {
            switch mark {
            case .stroke(let stroke):
                let width = StrokeGeometry.lineWidth(stroke.kind, width: stroke.width, shortSide: shortSide) * scale
                StrokeRenderer.draw(
                    stroke.kind, points: stroke.points.map(place), lineWidth: CGFloat(width), tint: stroke.tint,
                    in: ctx)
            case .arrow(let arrow):
                let curve = ArrowGeometry.Curve(
                    start: place(arrow.start), through: place(arrow.control), end: place(arrow.end))
                let width = CGFloat(ArrowGeometry.lineWidth(arrow.width, shortSide: shortSide) * scale)
                ArrowRenderer.draw(
                    arrow.style, curve: curve, lineWidth: width, tint: arrow.tint, edge: arrow.edge, in: ctx)
            case .note(let note):
                // A note is laid out at the size it is drawn, so its edge and shadow are in output pixels.
                var placed = note
                placed.center = PixelPoint(place(note.center))
                placed.rotation = note.rotation + rotation
                TextNoteRenderer.draw(placed, shortSide: shortSide * scale, in: ctx)
            }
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
