import CoreGraphics

enum RedactorError: Error, Equatable {
    case unreadablePixels
    case unbuildableImage
}

enum Redactor {
    /// Burns `redactions` into a copy of `image`. Rects are pixels of `image`, origin top-left.
    /// Fails closed: if the pixels cannot be edited, it throws rather than return the unredacted image.
    static func apply(_ redactions: [Redaction], to image: CGImage) throws -> CGImage {
        guard !redactions.isEmpty, image.width > 0, image.height > 0 else { return image }
        guard var buffer = PixelBuffer(image) else { throw RedactorError.unreadablePixels }
        for redaction in redactions {
            switch redaction.mode {
            case .blur:
                buffer.blur(redaction.rect)
            case .pixelate:
                buffer.pixelate(redaction.rect)
            case .erase:
                buffer.erase(redaction.rect)
            case .textOnly(let boxes):
                for box in boxes {
                    buffer.erase(PixelRect(x: box.x - 2, y: box.y - 2, width: box.width + 4, height: box.height + 4))
                }
            }
        }
        guard let output = buffer.makeImage() else { throw RedactorError.unbuildableImage }
        return output
    }
}
