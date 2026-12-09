import CoreGraphics

enum Renderer {
    /// For each screenshot turn, crop and redactions, then the backdrop under every card, then every screenshot's
    /// strokes, arrows and text over all of them. A mark belongs to its screenshot and is placed through that
    /// screenshot's place on the canvas, so it moves with it, but it is not cut by the crop or the card: it can sit on
    /// the backdrop. With one screenshot and no backdrop the canvas is the crop, so a mark past it is cut there.
    /// Preview and export both call this, so they cannot drift. maxPixel caps the longest output side; everything is
    /// laid out at that size rather than downscaled afterwards. Throws when a redaction cannot be burned in, so a
    /// caller can never export the unredacted pixels. `cache` lets renders of one edit share the burned-in shots. It
    /// never changes the picture. The cache forgets the screenshots `doc` no longer holds, unless `prunesCache` is
    /// false, for a render of part of the edit, such as the crop view's one screenshot.
    static func render(
        _ doc: ShotDocument, maxPixel: Int? = nil, photos: PhotoBackdropStore = .shared, cache: RenderCache? = nil,
        prunesCache: Bool = true
    ) throws -> CGImage {
        if prunesCache { cache?.keep(Set(doc.images.map(\.id))) }
        let composition = Layout.composition(for: doc)
        let outSize = outputSize(canvas: composition.size, maxPixel: maxPixel, budget: outputBudget(for: doc))
        if doc.images.count == 1, doc.backdrop == nil {
            let image = doc.images[0]
            let turned = image.orientedSize
            return try Raster.scaled(
                MarkRenderer.marked(
                    burned(image, cache: cache), strokes: image.strokes, arrows: image.arrows, notes: image.texts,
                    crop: Layout.effectiveCrop(image), shortSide: Double(min(turned.width, turned.height)),
                    size: outSize), to: outSize)
        }
        let sx = Double(outSize.width) / Double(composition.size.width)
        let sy = Double(outSize.height) / Double(composition.size.height)
        func scaled(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX * sx, y: rect.minY * sy, width: rect.width * sx, height: rect.height * sy)
        }
        let cards = try zip(doc.images, composition.placements).map { image, placement in
            BackdropRenderer.Card(
                image: try burned(image, cache: cache), imageRect: scaled(placement.imageRect),
                cardRect: scaled(placement.cardRect), rotation: placement.rotation)
        }
        return try BackdropRenderer.render(
            cards: cards, backdrop: doc.backdrop, canvas: outSize, photos: photos, cache: cache
        ) { ctx in
            for (image, placement) in zip(doc.images, composition.placements) {
                drawMarks(of: image, at: placement, sx: sx, sy: sy, in: ctx)
            }
        }
    }

    /// One screenshot turned, cropped and redacted, at the crop's own size.
    private static func burned(_ image: ShotImage, cache: RenderCache?) throws -> CGImage {
        try burned(image, crop: Layout.effectiveCrop(image), cache: cache)
    }

    /// One screenshot turned, cropped to `crop` and redacted, from `cache` when it holds it. The preview, the
    /// export and the text finder all take it from here, so they share the one cache entry. When `cache` holds the
    /// same shot with other boxes, only the boxes that changed are burned in again (`Redactor.apply(_:to:from:)`),
    /// and the pixels are the ones a whole burn gives.
    static func burned(_ image: ShotImage, crop: PixelRect, cache: RenderCache?) throws -> CGImage {
        func burn(_ kept: RenderCache.KeptBurn?) throws -> CGImage {
            let turned = cache == nil ? image.orientedImage : cache?.orientedImage(of: image)
            guard let turned else { throw RedactorError.unreadablePixels }
            let full = PixelRect(image.orientedSize)
            let cropped: CGImage
            if crop == full {
                cropped = turned
            } else {
                guard let part = turned.cropping(to: crop.cgRect) else { throw RedactorError.unreadablePixels }
                cropped = part
            }
            let redactions = cropLocalRedactions(image.redactions, crop: crop)
            guard let kept else { return try Redactor.apply(redactions, to: cropped) }
            let earlier = Redactor.Burn(
                image: kept.image, redactions: cropLocalRedactions(kept.redactions, crop: crop))
            return try Redactor.apply(redactions, to: cropped, from: earlier)
        }
        return try cache?.image(for: image, crop: crop, burn: burn) ?? burn(nil)
    }

    /// One screenshot's marks on the canvas, in output pixels with a top-left origin: each point goes through the
    /// screenshot's placement, its tilt included, then the output scale (`sx`, `sy`).
    private static func drawMarks(
        of image: ShotImage, at placement: Placement, sx: Double, sy: Double, in ctx: CGContext
    ) {
        let marks = MarkRenderer.Marks(image)
        guard !marks.isEmpty else { return }
        let turned = image.orientedSize
        MarkRenderer.draw(
            marks, shortSide: Double(min(turned.width, turned.height)), scale: placement.scale * min(sx, sy),
            rotation: placement.rotation,
            place: { point in
                let canvas = canvasPoint(of: point, at: placement)
                return CGPoint(x: canvas.x * sx, y: canvas.y * sy)
            }, in: ctx)
    }

    /// Where a point of a screenshot's turned frame lands on the canvas. The same as `Placement.canvasPoint(of:)`, with
    /// no turn applied to an untilted card, so a mark inside an untilted screenshot lands on the pixels it did when
    /// marks were drawn on the screenshot itself.
    static func canvasPoint(of point: PixelPoint, at placement: Placement) -> CGPoint {
        let flat = CGPoint(
            x: placement.imageRect.minX + (CGFloat(point.x) - CGFloat(placement.crop.x)) * placement.scale,
            y: placement.imageRect.minY + (CGFloat(point.y) - CGFloat(placement.crop.y)) * placement.scale)
        return placement.rotation == 0 ? flat : flat.applying(placement.transform)
    }

    /// The most pixels one render makes in the app, about 190 MB of bitmap. A full-size screenshot (at most 36 MP)
    /// fits with room for a backdrop. A long scrolling capture under a square backdrop would ask for hundreds of
    /// megapixels, and that allocation took the app down.
    static let appOutputPixels = 48_000_000
    /// "Edit in Shott" is ended by iOS at about 120 MB, so its renders stay near 48 MB of bitmap.
    static let extensionOutputPixels = 12_000_000
    static var maxOutputPixels: Int { SharedContainer.isExtension ? extensionOutputPixels : appOutputPixels }
    /// With a backdrop the canvas is a second bitmap beside the burned shot, so the extension makes it smaller still.
    static let extensionBackdropOutputPixels = 8_000_000

    /// The most pixels a render of `doc` makes.
    static func outputBudget(for doc: ShotDocument) -> Int {
        SharedContainer.isExtension && doc.backdrop != nil ? extensionBackdropOutputPixels : maxOutputPixels
    }

    /// The size a render of this canvas comes out at: scaled down so the long side fits `maxPixel`, and so the area
    /// fits `budget`. The shape is kept.
    static func outputSize(
        canvas: PixelSize, maxPixel: Int? = nil, budget: Int = Renderer.maxOutputPixels
    ) -> PixelSize {
        let longest = max(canvas.width, canvas.height)
        var scale = 1.0
        if let maxPixel, maxPixel > 0, maxPixel < longest { scale = Double(maxPixel) / Double(longest) }
        let pixels = Double(canvas.width) * Double(canvas.height) * scale * scale
        let isOverBudget = pixels > Double(budget)
        if isOverBudget { scale *= (Double(budget) / pixels).squareRoot() }
        func side(_ length: Int) -> Int {
            let scaled = Double(length) * scale
            return max(1, Int(isOverBudget ? scaled.rounded(.down) : scaled.rounded()))
        }
        return PixelSize(width: side(canvas.width), height: side(canvas.height))
    }

    /// Redaction rects are in the turned frame. The redactor sees the cropped image, so clip to the crop and shift.
    /// A word box is shifted whole, not clipped: the redactor pads it by a quarter of the word's height, and that
    /// margin must come from the whole word, so a cropped shot hides the same pixels an uncropped one does. A word
    /// is kept when its padded box reaches into the crop.
    static func cropLocalRedactions(_ redactions: [Redaction], crop: PixelRect) -> [Redaction] {
        redactions.compactMap { redaction in
            guard let rect = local(redaction.rect, crop: crop) else { return nil }
            var result = redaction
            result.rect = rect
            if case .text(let boxes) = redaction.target {
                result.target = .text(
                    boxes: boxes.compactMap { box in
                        guard local(Redactor.padded(box), crop: crop) != nil else { return nil }
                        return PixelRect(x: box.x - crop.x, y: box.y - crop.y, width: box.width, height: box.height)
                    })
            }
            return result
        }
    }

    private static func local(_ rect: PixelRect, crop: PixelRect) -> PixelRect? {
        let minX = max(rect.x, crop.x), minY = max(rect.y, crop.y)
        let maxX = min(rect.x + rect.width, crop.x + crop.width)
        let maxY = min(rect.y + rect.height, crop.y + crop.height)
        guard maxX > minX, maxY > minY else { return nil }
        return PixelRect(x: minX - crop.x, y: minY - crop.y, width: maxX - minX, height: maxY - minY)
    }
}
