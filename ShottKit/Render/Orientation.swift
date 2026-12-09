import CoreGraphics

/// Quarter turns of a shot. The source image stays as it was decoded; crop and redactions live in the turned frame,
/// and the renderer turns the pixels once, before the crop, so preview and export stay the same.
enum Orientation {
    static func normalized(_ quarters: Int) -> Int { ((quarters % 4) + 4) % 4 }

    static func size(_ size: PixelSize, quarters: Int) -> PixelSize {
        normalized(quarters) % 2 == 0 ? size : PixelSize(width: size.height, height: size.width)
    }

    /// One clockwise quarter turn. Origin stays top-left: `(x, y, w, h)` in `(W, H)` becomes `(H - y - h, x, h, w)`.
    static func rotateCW(_ rect: PixelRect, in size: PixelSize) -> PixelRect {
        PixelRect(
            x: size.height - rect.y - rect.height, y: rect.x, width: rect.height, height: rect.width)
    }

    static func rotateCW(_ redaction: Redaction, in size: PixelSize) -> Redaction {
        var turned = redaction
        turned.rect = rotateCW(redaction.rect, in: size)
        turned.drawn = redaction.drawn.map { rotateCW($0, in: size) }
        if case .text(let boxes) = redaction.target {
            turned.target = .text(boxes: boxes.map { rotateCW($0, in: size) })
        }
        return turned
    }

    /// A point turns with the frame: `(x, y)` in `(W, H)` becomes `(H - y, x)`.
    static func rotateCW(_ point: PixelPoint, in size: PixelSize) -> PixelPoint {
        PixelPoint(x: Double(size.height) - point.y, y: point.x)
    }

    static func rotateCW(_ arrow: Arrow, in size: PixelSize) -> Arrow {
        var turned = arrow
        turned.start = rotateCW(arrow.start, in: size)
        turned.control = rotateCW(arrow.control, in: size)
        turned.end = rotateCW(arrow.end, in: size)
        return turned
    }

    static func rotateCW(_ stroke: Stroke, in size: PixelSize) -> Stroke {
        var turned = stroke
        turned.points = stroke.points.map { rotateCW($0, in: size) }
        return turned
    }

    /// A note's center turns with the frame. Its words stay upright.
    static func rotateCW(_ note: TextNote, in size: PixelSize) -> TextNote {
        var turned = note
        turned.center = rotateCW(note.center, in: size)
        return turned
    }

    /// The boxes after `quarters` clockwise quarter turns of a frame that was `size` before the first one.
    static func rotateCW(_ redactions: [Redaction], in size: PixelSize, quarters: Int) -> [Redaction] {
        var redactions = redactions
        var size = size
        for _ in 0..<normalized(quarters) {
            redactions = redactions.map { rotateCW($0, in: size) }
            size = PixelSize(width: size.height, height: size.width)
        }
        return redactions
    }

    /// The rects after `quarters` clockwise quarter turns of a frame that was `size` before the first one.
    static func rotateCW(_ boxes: [PixelRect], in size: PixelSize, quarters: Int) -> [PixelRect] {
        var boxes = boxes
        var size = size
        for _ in 0..<normalized(quarters) {
            boxes = boxes.map { rotateCW($0, in: size) }
            size = PixelSize(width: size.height, height: size.width)
        }
        return boxes
    }

    /// The source turned clockwise `quarters` times. Nil only when the pixels cannot be read.
    static func image(_ image: CGImage, quarters: Int) -> CGImage? {
        let turns = normalized(quarters)
        guard turns != 0 else { return image }
        guard var buffer = PixelBuffer(image) else { return nil }
        for _ in 0..<turns { buffer.rotateClockwise() }
        return buffer.makeImage()
    }
}

extension ShotImage {
    var orientedSize: PixelSize { Orientation.size(source.pixelSize, quarters: quarters) }

    /// The source turned `quarters` times. Nil when the pixels cannot be read: a caller must not fall back to the
    /// unturned source, whose pixels do not match the boxes.
    var orientedImage: CGImage? { Orientation.image(source.cgImage, quarters: quarters) }
}
