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
            case .text(let boxes) where redaction.style == .blur:
                // One soft bar per run of words: blurred, then washed with the tint, so the line reads as hidden
                // rather than smudged.
                for bar in lineBars(boxes.map(padded)) {
                    buffer.blur(bar)
                    buffer.tint(bar, rgb: redaction.tint.rgb, opacity: barOpacity)
                }
            case .text(let boxes) where redaction.style == .erase:
                // A line is cleared as one piece, so the ground between its words matches.
                for bar in lineBars(boxes.map(padded)) { buffer.erase(bar) }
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

    static let barOpacity = 0.72

    /// Joins word boxes into bars, one per run of words on a line. Boxes are on one line when they overlap by half
    /// the shorter height, and join when the gap between them is under the taller height.
    static func lineBars(_ boxes: [PixelRect]) -> [PixelRect] {
        var bars: [PixelRect] = []
        for box in boxes.sorted(by: { ($0.y, $0.x) < ($1.y, $1.x) }) {
            if let index = bars.firstIndex(where: { joins($0, box) }) {
                bars[index] = union(bars[index], box)
            } else {
                bars.append(box)
            }
        }
        return bars
    }

    private static func joins(_ bar: PixelRect, _ box: PixelRect) -> Bool {
        let overlap = min(bar.y + bar.height, box.y + box.height) - max(bar.y, box.y)
        guard overlap * 2 >= min(bar.height, box.height) else { return false }
        let gap = max(box.x - (bar.x + bar.width), bar.x - (box.x + box.width))
        return gap < max(bar.height, box.height)
    }

    private static func union(_ a: PixelRect, _ b: PixelRect) -> PixelRect {
        let x = min(a.x, b.x), y = min(a.y, b.y)
        return PixelRect(
            x: x, y: y, width: max(a.x + a.width, b.x + b.width) - x, height: max(a.y + a.height, b.y + b.height) - y)
    }

    /// OCR boxes hug the glyphs. A margin of a quarter of the word's height also covers ascenders, descenders and
    /// anti-aliasing, and gives a blur or pixelate enough room to smear the word past its own outline.
    static func padded(_ box: PixelRect) -> PixelRect {
        let pad = max(2, box.height / 4)
        return PixelRect(x: box.x - pad, y: box.y - pad, width: box.width + 2 * pad, height: box.height + 2 * pad)
    }
}
