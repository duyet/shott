import CoreGraphics
import Foundation

/// A line, an arrow or a note the editor lifts off the preview while a drag moves it (docs/design/canvas-marks.md,
/// "Lifted marks"). Preview only: an export never draws it, so exports keep their pixels.
enum LiftedMark: Equatable, Sendable {
    case stroke(Stroke)
    case arrow(Arrow)
    case note(TextNote)

    /// The point a move carries: a line's first point, an arrow's start, a note's center.
    var anchor: PixelPoint {
        switch self {
        case .stroke(let stroke): stroke.points.first ?? PixelPoint(x: 0, y: 0)
        case .arrow(let arrow): arrow.start
        case .note(let note): note.center
        }
    }

    /// Whether `other` is this mark moved and nothing else, so this mark's layer, shifted, shows it. A move adds the
    /// same shift to every point, give or take rounding.
    func isMoved(to other: LiftedMark) -> Bool {
        let dx = other.anchor.x - anchor.x
        let dy = other.anchor.y - anchor.y
        func near(_ a: PixelPoint, _ b: PixelPoint) -> Bool {
            abs(a.x + dx - b.x) < 0.01 && abs(a.y + dy - b.y) < 0.01
        }
        switch (self, other) {
        case (.stroke(let a), .stroke(let b)):
            return a.id == b.id && a.kind == b.kind && a.width == b.width && a.tint == b.tint
                && a.points.count == b.points.count
                && zip(a.points, b.points).allSatisfy { pair in near(pair.0, pair.1) }
        case (.arrow(let a), .arrow(let b)):
            return a.id == b.id && a.style == b.style && a.width == b.width && a.tint == b.tint
                && near(a.start, b.start) && near(a.control, b.control) && near(a.end, b.end)
        case (.note(let a), .note(let b)):
            var moved = a
            moved.center = b.center
            return moved == b
        default:
            return false
        }
    }

    /// The marks to draw: this one alone.
    var marks: MarkRenderer.Marks {
        switch self {
        case .stroke(let stroke): MarkRenderer.Marks(strokes: [stroke], arrows: [], notes: [])
        case .arrow(let arrow): MarkRenderer.Marks(strokes: [], arrows: [arrow], notes: [])
        case .note(let note): MarkRenderer.Marks(strokes: [], arrows: [], notes: [note])
        }
    }

    /// What the mark covers in image pixels of the turned frame, grown so its edge, halo and shadow fit.
    func extent(shortSide: Double) -> CGRect {
        switch self {
        case .stroke(let stroke):
            return StrokeGeometry.bounds(of: stroke, shortSide: shortSide).insetBy(dx: -2, dy: -2)
        case .arrow(let arrow):
            // The head reaches about twice the line width off the curve; the halo and shadow a little more.
            let width = CGFloat(ArrowGeometry.lineWidth(arrow.width, shortSide: shortSide))
            return arrow.bounds.insetBy(dx: -4 * width - 2, dy: -4 * width - 2)
        case .note(let note):
            // The shadow spreads a quarter of the font size and drops a twentieth more.
            let layout = TextNoteLayout(note, shortSide: shortSide)
            let grow = layout.fontSize * 0.6 + 2
            return layout.bounds.insetBy(dx: -grow, dy: -grow)
        }
    }
}

/// One mark drawn alone on a transparent bitmap the size of the part of the canvas it covers, at a preview's scale.
/// The editor shows it over a preview rendered without the mark, so a drag moves the mark with its outline and never
/// renders the whole picture per move.
struct MarkLayer: Sendable {
    /// The mark as drawn here. The canvas shifts, turns and sizes the layer from it to the mark as it is now.
    let mark: LiftedMark
    let image: CGImage
    /// Where the bitmap sits on the canvas, in canvas pixels (`Composition.size`) with a top-left origin.
    let frame: CGRect

    /// `mark` of the screenshot `imageID` drawn as `Renderer.render(doc, maxPixel:)` draws it: through the
    /// screenshot's placement and the output scale, with the same `MarkRenderer.draw`. The edge of the canvas cuts it,
    /// as it cuts the render. Nil when the mark lies wholly off the canvas or the screenshot is not in `doc`.
    static func render(
        _ mark: LiftedMark, of imageID: UUID, in doc: ShotDocument, maxPixel: Int?
    ) throws -> MarkLayer? {
        let composition = Layout.composition(for: doc)
        guard let placement = composition.placement(of: imageID),
            let image = doc.images.first(where: { $0.id == imageID })
        else { return nil }
        let out = Renderer.outputSize(
            canvas: composition.size, maxPixel: maxPixel, budget: Renderer.outputBudget(for: doc))
        let sx = Double(out.width) / Double(max(composition.size.width, 1))
        let sy = Double(out.height) / Double(max(composition.size.height, 1))
        let turned = image.orientedSize
        let shortSide = Double(min(turned.width, turned.height))
        func place(_ point: PixelPoint) -> CGPoint {
            let canvas = Renderer.canvasPoint(of: point, at: placement)
            return CGPoint(x: canvas.x * sx, y: canvas.y * sy)
        }
        let extent = mark.extent(shortSide: shortSide)
        guard !extent.isNull, !extent.isEmpty else { return nil }
        let corners = [
            CGPoint(x: extent.minX, y: extent.minY), CGPoint(x: extent.maxX, y: extent.minY),
            CGPoint(x: extent.maxX, y: extent.maxY), CGPoint(x: extent.minX, y: extent.maxY),
        ].map { place(PixelPoint($0)) }
        let xs = corners.map(\.x), ys = corners.map(\.y)
        let box = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
            .intersection(CGRect(x: 0, y: 0, width: out.width, height: out.height)).integral
        guard !box.isNull, box.width >= 1, box.height >= 1 else { return nil }
        let ctx = try Raster.makeContext(width: Int(box.width), height: Int(box.height))
        // Points have a top-left origin, and the bitmap starts at the box's corner.
        ctx.translateBy(x: 0, y: box.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.translateBy(x: -box.minX, y: -box.minY)
        MarkRenderer.draw(
            mark.marks, shortSide: shortSide, scale: placement.scale * min(sx, sy), rotation: placement.rotation,
            place: place, in: ctx)
        return MarkLayer(
            mark: mark, image: try Raster.finish(ctx),
            frame: CGRect(x: box.minX / sx, y: box.minY / sy, width: box.width / sx, height: box.height / sy))
    }
}
