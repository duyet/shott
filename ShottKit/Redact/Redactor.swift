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
            switch redaction.target {
            case .area:
                hide(redaction.rect, style: redaction.style, in: &buffer)
            case .text(let boxes):
                for box in boxes { hide(padded(box), style: redaction.style, in: &buffer) }
            }
        }
        guard let output = buffer.makeImage() else { throw RedactorError.unbuildableImage }
        return output
    }

    private static func hide(_ rect: PixelRect, style: RedactStyle, in buffer: inout PixelBuffer) {
        switch style {
        case .blur: buffer.blur(rect)
        case .pixelate: buffer.pixelate(rect)
        case .erase: buffer.erase(rect)
        }
    }

    /// OCR boxes hug the glyphs. A margin of a quarter of the word's height also covers ascenders, descenders and
    /// anti-aliasing, and gives a blur or pixelate enough room to smear the word past its own outline.
    static func padded(_ box: PixelRect) -> PixelRect {
        let pad = max(2, box.height / 4)
        return PixelRect(x: box.x - pad, y: box.y - pad, width: box.width + 2 * pad, height: box.height + 2 * pad)
    }
}
