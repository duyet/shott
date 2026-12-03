import CoreGraphics

enum Renderer {
    /// crop, then redactions, then backdrop. Preview and export both call this, so they cannot drift.
    /// maxPixel caps the longest output side; everything is laid out at that size rather than downscaled afterwards.
    /// Throws when a redaction cannot be burned in, so a caller can never export the unredacted pixels.
    /// `cache` lets renders of one edit share the burned-in shot. It never changes the picture.
    static func render(
        _ doc: ShotDocument, maxPixel: Int? = nil, photos: PhotoBackdropStore = .shared, cache: RenderCache? = nil
    ) throws -> CGImage {
        let crop = Layout.effectiveCrop(doc)
        func burn() throws -> CGImage {
            let turned = doc.orientedImage
            let full = PixelRect(doc.orientedSize)
            let cropped = crop == full ? turned : (turned.cropping(to: crop.cgRect) ?? turned)
            return try Redactor.apply(cropLocalRedactions(doc.redactions, crop: crop), to: cropped)
        }
        let redacted = try cache?.image(for: doc, crop: crop, burn: burn) ?? burn()

        let layout = Layout.canvas(for: doc)
        let longest = max(layout.size.width, layout.size.height)
        let scale: Double
        if let maxPixel, maxPixel > 0, maxPixel < longest {
            scale = Double(maxPixel) / Double(longest)
        } else {
            scale = 1
        }
        let outSize = PixelSize(
            width: max(1, Int((Double(layout.size.width) * scale).rounded())),
            height: max(1, Int((Double(layout.size.height) * scale).rounded()))
        )

        guard let backdrop = doc.backdrop else {
            return Raster.scaled(redacted, to: outSize)
        }
        let sx = Double(outSize.width) / Double(layout.size.width)
        let sy = Double(outSize.height) / Double(layout.size.height)
        let imageRect = CGRect(
            x: layout.imageRect.minX * sx, y: layout.imageRect.minY * sy,
            width: layout.imageRect.width * sx, height: layout.imageRect.height * sy
        )
        return BackdropRenderer.render(
            image: redacted, backdrop: backdrop, canvas: outSize, imageRect: imageRect, photos: photos)
    }

    /// Redaction rects are in the turned frame. The redactor sees the cropped image, so clip to the crop and shift.
    static func cropLocalRedactions(_ redactions: [Redaction], crop: PixelRect) -> [Redaction] {
        redactions.compactMap { redaction in
            guard let rect = local(redaction.rect, crop: crop) else { return nil }
            var result = redaction
            result.rect = rect
            if case .text(let boxes) = redaction.target {
                result.target = .text(boxes: boxes.compactMap { local($0, crop: crop) })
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
