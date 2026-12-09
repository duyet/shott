import SwiftUI

/// The mark a drag holds off the preview (`EditorModel.Lift`), drawn where the drag has it, so it moves with its
/// outline at the touch rate while the preview under it, rendered once without it, stays still. A line, an arrow or a
/// note is its own small layer, shifted from where it was drawn to where it is now (a note is also turned and sized
/// about its center); the model draws the layer again only when the mark changes by more than a move. A box burns its
/// pixels in, so it shows a live stand-in on its frame: the picture under it blurred or pixelated, or its fill. The
/// real render replaces both when the drag ends. It sits on the preview's fitted frame under the outlines and handles,
/// is cut by the canvas edge as the render is, and takes no touches.
struct LiftedMarkView: View {
    let model: EditorModel
    /// The preview on screen, its layout, and the size it is shown at.
    let preview: CGImage
    let composition: Composition
    let fitted: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let lift = model.shownLift, let placement = composition.placement(of: lift.imageID),
                let image = model.document.images.first(where: { $0.id == lift.imageID })
            {
                if case .redaction(let id) = lift.mark {
                    if let box = image.redactions.first(where: { $0.id == id }) {
                        boxStandIn(box, placement: placement)
                    }
                } else if let layer = model.liftLayer, let mark = model.liftedMark(lift) {
                    let size = image.orientedSize
                    layerView(layer, now: mark, placement: placement, shortSide: Double(min(size.width, size.height)))
                }
            }
        }
        .frame(width: fitted.width, height: fitted.height, alignment: .topLeading)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Display points per canvas pixel.
    private var k: CGFloat { fitted.width / CGFloat(max(composition.size.width, 1)) }

    private func display(_ point: PixelPoint, at placement: Placement) -> CGPoint {
        let canvas = Renderer.canvasPoint(of: point, at: placement)
        return CGPoint(x: canvas.x * k, y: canvas.y * k)
    }

    private func unit(_ point: CGPoint) -> UnitPoint {
        UnitPoint(x: point.x / max(fitted.width, 1), y: point.y / max(fitted.height, 1))
    }

    // MARK: Lines, arrows and notes

    /// The layer moved from the mark it was drawn for to the mark now: a shift of its anchor, and for a note the turn
    /// and the size change about its center, the same change the outline shows.
    private func layerView(_ layer: MarkLayer, now mark: LiftedMark, placement: Placement, shortSide: Double)
        -> some View
    {
        let frame = CGRect(
            x: layer.frame.minX * k, y: layer.frame.minY * k, width: layer.frame.width * k,
            height: layer.frame.height * k)
        let from = display(layer.mark.anchor, at: placement)
        let to = display(mark.anchor, at: placement)
        var turn = 0.0
        var scale = 1.0
        if case .note(let drawn) = layer.mark, case .note(let note) = mark {
            turn = note.rotation - drawn.rotation
            scale =
                TextNoteLayout.fontSize(note.size, shortSide: shortSide)
                / max(TextNoteLayout.fontSize(drawn.size, shortSide: shortSide), 0.0001)
        }
        var isMarker = false
        if case .stroke(let stroke) = mark { isMarker = stroke.kind == .marker }
        return Image(decorative: layer.image, scale: 1)
            .resizable()
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
            .frame(width: fitted.width, height: fitted.height, alignment: .topLeading)
            .scaleEffect(scale, anchor: unit(from))
            .rotationEffect(.radians(turn), anchor: unit(from))
            .offset(x: to.x - from.x, y: to.y - from.y)
            // A marker darkens what is under it in the render; the layer alone has nothing under it.
            .blendMode(isMarker ? .multiply : .normal)
    }

    // MARK: Boxes

    /// A box's look on its frame, from the preview under it, which was rendered without the box: blurred or
    /// pixelated as the burn-in would, or its fill. Over the whole box, also for a box that hides only words, until
    /// the real render comes.
    private func boxStandIn(_ box: Redaction, placement: Placement) -> some View {
        let rect = box.rect.cgRect
        let corners = [
            CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY),
        ].map { display(PixelPoint($0), at: placement) }
        var outline = Path()
        outline.addLines(corners)
        outline.closeSubpath()
        // Preview pixels per display point, and display points per image pixel.
        let density = CGFloat(preview.width) / max(fitted.width, 1)
        let perPixel = CGFloat(placement.scale) * k
        let wanted = CGRect(
            x: outline.boundingRect.minX * density, y: outline.boundingRect.minY * density,
            width: outline.boundingRect.width * density, height: outline.boundingRect.height * density
        )
        .integral.intersection(CGRect(x: 0, y: 0, width: preview.width, height: preview.height))
        let under = wanted.isNull || wanted.isEmpty ? nil : preview.cropping(to: wanted)
        let shown =
            under == nil
            ? CGRect.zero
            : CGRect(
                x: wanted.minX / density, y: wanted.minY / density, width: wanted.width / density,
                height: wanted.height / density)
        let short = min(box.rect.width, box.rect.height)
        return ZStack(alignment: .topLeading) {
            switch box.style {
            case .solid:
                box.tint.color
            case .erase:
                // Erase fills the box from its edges: about the picture's own color there.
                if let under, let fill = Self.reduced(under, width: 1, height: 1) {
                    Image(decorative: fill, scale: 1).resizable()
                }
                if box.tint != .gray { box.tint.color.opacity(Redactor.eraseWash) }
            case .blur:
                if let under {
                    let radius = CGFloat(Redactor.areaBlurRadius(short: short, strength: box.strength)) * perPixel
                    Image(decorative: under, scale: 1)
                        .resizable()
                        .frame(width: shown.width, height: shown.height)
                        .blur(radius: radius * 0.6, opaque: true)
                        .offset(x: shown.minX, y: shown.minY)
                }
                if box.tint != .gray { box.tint.color.opacity(Redactor.barWash) }
            case .pixelate:
                if let under {
                    let block = max(CGFloat(PixelBuffer.pixelBlock(short: short, strength: box.strength)) * perPixel, 1)
                    if let blocks = Self.reduced(
                        under, width: Int((shown.width / block).rounded(.up)),
                        height: Int((shown.height / block).rounded(.up)))
                    {
                        Image(decorative: blocks, scale: 1)
                            .resizable()
                            .interpolation(.none)
                            .frame(width: shown.width, height: shown.height)
                            .offset(x: shown.minX, y: shown.minY)
                    }
                }
            }
        }
        .frame(width: fitted.width, height: fitted.height, alignment: .topLeading)
        .mask(alignment: .topLeading) { outline.fill() }
    }

    /// `image` drawn small, each pixel the average of what it covers.
    private static func reduced(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        guard let ctx = try? Raster.makeContext(width: max(width, 1), height: max(height, 1)) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: max(width, 1), height: max(height, 1)))
        return ctx.makeImage()
    }
}
