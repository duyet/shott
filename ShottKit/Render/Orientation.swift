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
        if case .text(let boxes) = redaction.target {
            turned.target = .text(boxes: boxes.map { rotateCW($0, in: size) })
        }
        return turned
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

extension ShotDocument {
    var orientedSize: PixelSize { Orientation.size(source.pixelSize, quarters: quarters) }

    var orientedImage: CGImage { Orientation.image(source.cgImage, quarters: quarters) ?? source.cgImage }
}
