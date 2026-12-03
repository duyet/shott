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

extension PixelBuffer {
    /// One clockwise quarter turn. Row 0 stays the top, matching `PixelRect`.
    mutating func rotateClockwise() {
        let srcW = width
        let srcH = height
        let dstW = srcH
        let dstH = srcW
        var next = [UInt8](repeating: 0, count: dstW * dstH * 4)
        next.withUnsafeMutableBytes { dstRaw in
            bytes.withUnsafeBytes { srcRaw in
                guard let src = srcRaw.baseAddress, let dst = dstRaw.baseAddress else { return }
                let s = src.bindMemory(to: UInt8.self, capacity: srcW * srcH * 4)
                let d = dst.bindMemory(to: UInt8.self, capacity: dstW * dstH * 4)
                for y in 0..<srcH {
                    for x in 0..<srcW {
                        let from = (y * srcW + x) * 4
                        // (x, y) -> (H - 1 - y, x)
                        let to = (x * dstW + (srcH - 1 - y)) * 4
                        d[to] = s[from]
                        d[to + 1] = s[from + 1]
                        d[to + 2] = s[from + 2]
                        d[to + 3] = s[from + 3]
                    }
                }
            }
        }
        bytes = next
        width = dstW
        height = dstH
    }
}
