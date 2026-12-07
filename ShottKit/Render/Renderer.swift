import CoreGraphics

enum Renderer {
    /// Turn, crop, redactions, strokes, arrows, text, then backdrop. Preview and export both call this, so they cannot drift.
    /// maxPixel caps the longest output side; everything is laid out at that size rather than downscaled afterwards.
    /// Throws when a redaction cannot be burned in, so a caller can never export the unredacted pixels.
    /// `cache` lets renders of one edit share the burned-in shot. It never changes the picture.
    static func render(
        _ doc: ShotDocument, maxPixel: Int? = nil, photos: PhotoBackdropStore = .shared, cache: RenderCache? = nil
    ) throws -> CGImage {
        let image = doc.images[0]
        let crop = Layout.effectiveCrop(image)
        func burn() throws -> CGImage {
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
            return try Redactor.apply(cropLocalRedactions(image.redactions, crop: crop), to: cropped)
        }
        let redacted = try cache?.image(for: image, crop: crop, burn: burn) ?? burn()

        let layout = Layout.canvas(for: doc)
        let outSize = outputSize(canvas: layout.size, maxPixel: maxPixel)

        // Strokes, arrows and text go on the redacted shot at the size it is drawn, before the backdrop.
        let turned = image.orientedSize
        func marked(_ size: PixelSize) throws -> CGImage {
            try MarkRenderer.marked(
                redacted, strokes: image.strokes, arrows: image.arrows, notes: image.texts, crop: crop,
                shortSide: Double(min(turned.width, turned.height)), size: size)
        }
        guard let backdrop = doc.backdrop else {
            return try Raster.scaled(marked(outSize), to: outSize)
        }
        let sx = Double(outSize.width) / Double(layout.size.width)
        let sy = Double(outSize.height) / Double(layout.size.height)
        func scaled(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX * sx, y: rect.minY * sy, width: rect.width * sx, height: rect.height * sy)
        }
        let shot = scaled(layout.imageRect).size
        let shotSize = PixelSize(width: max(Int(shot.width.rounded()), 1), height: max(Int(shot.height.rounded()), 1))
        return try BackdropRenderer.render(
            image: marked(shotSize), backdrop: backdrop, canvas: outSize, imageRect: scaled(layout.imageRect),
            cardRect: scaled(layout.cardRect), photos: photos, cache: cache)
    }

    /// The most pixels one render makes in the app, about 190 MB of bitmap. A full-size screenshot (at most 36 MP)
    /// fits with room for a backdrop. A long scrolling capture under a square backdrop would ask for hundreds of
    /// megapixels, and that allocation took the app down.
    static let appOutputPixels = 48_000_000
    /// "Edit in Shott" is ended by iOS at about 120 MB, so its renders stay near 48 MB of bitmap.
    static let extensionOutputPixels = 12_000_000
    static var maxOutputPixels: Int { SharedContainer.isExtension ? extensionOutputPixels : appOutputPixels }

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
