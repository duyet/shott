import CoreGraphics

enum RedactorError: Error, Equatable {
    case unreadablePixels
    case unbuildableImage
}

enum Redactor {
    /// Burns `redactions` into a copy of `image`. Rects are pixels of `image`, origin top-left.
    /// Fails closed: if the pixels cannot be edited, it throws rather than return the unredacted image.
    /// Only the part of the image the boxes reach is read into an editable buffer. The rest is drawn once, as it was.
    static func apply(_ redactions: [Redaction], to image: CGImage) throws -> CGImage {
        guard !redactions.isEmpty, image.width > 0, image.height > 0 else { return image }
        let full = PixelRect(PixelSize(width: image.width, height: image.height))
        guard let region = affectedRegion(redactions, in: full) else { return image }
        guard let part = image.cropping(to: region.cgRect), var buffer = PixelBuffer(part) else {
            throw RedactorError.unreadablePixels
        }
        burn(redactions.map { shifted($0, dx: -region.x, dy: -region.y) }, into: &buffer)
        guard let patch = buffer.makeImage() else { throw RedactorError.unbuildableImage }
        if region == full { return patch }
        guard let output = PixelBuffer.composite(patch, over: image, at: region) else {
            throw RedactorError.unbuildableImage
        }
        return output
    }

    /// Pixels read just outside a box: erase samples a ring 3 pixels wide, and round corners one pixel. The region
    /// keeps that much around the boxes, so an edit sees the same neighbors it would in the whole image.
    static let regionMargin = 4

    /// The part of an image of `bounds` that `redactions` can change or read: every area box and every padded word
    /// box together, plus `regionMargin`. Nil when no box reaches the image.
    static func affectedRegion(_ redactions: [Redaction], in bounds: PixelRect) -> PixelRect? {
        var rects: [PixelRect] = []
        for redaction in redactions {
            switch redaction.target {
            case .area: rects.append(redaction.rect)
            case .text(let boxes): rects += boxes.map(padded)
            }
        }
        guard let first = rects.first else { return nil }
        let joined = rects.dropFirst().reduce(first, union)
        let x0 = max(joined.x - regionMargin, bounds.x)
        let y0 = max(joined.y - regionMargin, bounds.y)
        let x1 = min(joined.x + joined.width + regionMargin, bounds.x + bounds.width)
        let y1 = min(joined.y + joined.height + regionMargin, bounds.y + bounds.height)
        guard x1 > x0, y1 > y0 else { return nil }
        return PixelRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    private static func shifted(_ redaction: Redaction, dx: Int, dy: Int) -> Redaction {
        func move(_ rect: PixelRect) -> PixelRect {
            PixelRect(x: rect.x + dx, y: rect.y + dy, width: rect.width, height: rect.height)
        }
        var result = redaction
        result.rect = move(redaction.rect)
        if case .text(let boxes) = redaction.target { result.target = .text(boxes: boxes.map(move)) }
        return result
    }

    static func burn(_ redactions: [Redaction], into buffer: inout PixelBuffer) {
        for redaction in redactions {
            switch redaction.target {
            case .area:
                cover(redaction, rect: redaction.rect, in: &buffer)
            case .text(let boxes) where redaction.style == .blur:
                // One soft band per line. A wide blur along the line dissolves the letters, and a short one across
                // it blends the rows, so no streak is left and the ground behind the line keeps its color. A light
                // wash with rounded corners shifts the band toward the picked color and marks it as hidden.
                let scale = amount(redaction.strength)
                for bar in lineBars(boxes.map(padded)) {
                    let radius = Int((Double(max(bar.height, 8)) * scale).rounded())
                    guard radius > 0 else { continue }
                    let corner = Double(bar.height) / 3
                    buffer.blur(bar, radiusX: radius, radiusY: max(2, bar.height / 6))
                    buffer.roundCorners(bar, cornerRadius: corner)
                    buffer.wash(bar, rgb: redaction.tint.rgb, opacity: barWash, cornerRadius: corner)
                }
            case .text(let boxes) where redaction.style == .solid:
                // One flat bar per line, the height of the line.
                for bar in lineBars(boxes.map(padded)) {
                    buffer.wash(bar, rgb: redaction.tint.rgb, opacity: 1)
                }
            case .text(let boxes) where redaction.style == .erase:
                // A line is cleared as one piece, so the ground between its words matches. Gray leaves that ground.
                // Another color washes it afterwards.
                for bar in lineBars(boxes.map(padded)) {
                    buffer.erase(bar)
                    if redaction.tint != .gray {
                        buffer.wash(bar, rgb: redaction.tint.rgb, opacity: eraseWash)
                    }
                }
            case .text(let boxes):
                for box in boxes { cover(redaction, rect: padded(box), in: &buffer) }
            }
        }
    }

    private static func cover(_ redaction: Redaction, rect: PixelRect, in buffer: inout PixelBuffer) {
        switch redaction.style {
        case .blur:
            guard let r = buffer.clamped(rect), r.width > 1, r.height > 1 else { return }
            let radius = areaBlurRadius(short: min(r.width, r.height), strength: redaction.strength)
            buffer.blur(rect, radiusX: radius, radiusY: radius)
            // Gray is the ground's own color. Any other tint is a flat wash, so a rect can be recolored.
            if redaction.tint != .gray { buffer.wash(rect, rgb: redaction.tint.rgb, opacity: barWash) }
        case .pixelate:
            buffer.pixelate(rect, strength: redaction.strength)
        case .solid:
            buffer.wash(rect, rgb: redaction.tint.rgb, opacity: 1)
        case .erase:
            buffer.erase(rect)
            if redaction.tint != .gray { buffer.wash(rect, rgb: redaction.tint.rgb, opacity: eraseWash) }
        }
    }

    /// How much of the full blur a strength gives: two thirds at the soft end. Every setting has to hide. With less,
    /// a box drawn around one line of text left the line readable in the exported image.
    static func amount(_ strength: Double) -> Double { (2 + Layout.clamp(strength, 0, 1)) / 3 }

    /// The radius of an area blur: half the box's short side at full strength, a third at the soft end.
    static func areaBlurRadius(short: Int, strength: Double) -> Int {
        Int((Double(max(6, short / 2)) * amount(strength)).rounded())
    }

    /// Light enough that a white page stays lighter than the tint, and a dark line stays darker than the page.
    static let barWash = 0.4
    static let eraseWash = 0.45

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

    /// The outline a text redaction shows: the padded word boxes together, inside an image of `size`. A box drawn
    /// loosely around a line then fits the words it hides. Nil with no boxes.
    static func outline(of boxes: [PixelRect], in size: PixelSize) -> PixelRect? {
        guard let first = boxes.first else { return nil }
        let joined = boxes.dropFirst().reduce(padded(first)) { union($0, padded($1)) }
        let x0 = max(joined.x, 0), y0 = max(joined.y, 0)
        let x1 = min(joined.x + joined.width, size.width), y1 = min(joined.y + joined.height, size.height)
        guard x1 > x0, y1 > y0 else { return nil }
        return PixelRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// OCR boxes hug the glyphs. A margin of a quarter of the word's height also covers ascenders, descenders and
    /// anti-aliasing, and gives a blur or pixelate enough room to smear the word past its own outline.
    static func padded(_ box: PixelRect) -> PixelRect {
        let pad = max(2, box.height / 4)
        return PixelRect(x: box.x - pad, y: box.y - pad, width: box.width + 2 * pad, height: box.height + 2 * pad)
    }
}

extension Redaction {
    /// Whether this box hides what is in `box`. An area box hides all it covers. A text box hides it only when the
    /// padded bar that one of its words burns in covers all of it. Anything less, and auto-hide adds its own box: a
    /// duplicate box is harmless, a half-hidden detail is not.
    func hides(_ box: PixelRect) -> Bool {
        switch target {
        case .area:
            return rect.cgRect.contains(box.cgRect)
        case .text(let words):
            return words.contains { Redactor.padded($0).cgRect.contains(box.cgRect) }
        }
    }
}
