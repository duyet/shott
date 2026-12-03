import Foundation

extension PixelBuffer {
    /// Replaces `rect` with block averages, in blocks too big to read text through.
    mutating func pixelate(_ rect: PixelRect, strength: Double = 1) {
        guard let r = clamped(rect) else { return }
        averageBlocks(in: r, block: Self.pixelBlock(short: min(r.width, r.height), strength: strength))
    }

    /// A box around one or two lines of text gets blocks this big, or half its short side when that is smaller.
    /// At three times the scale of an iPhone screenshot this is the height of a headline's capital letters.
    static let lineBlock = 48

    /// The side of one block. A large box gets blocks a sixth of its short side. A box around a line of text is only
    /// about 1.5 times as tall as its letters, and a sixth of that left the line readable, so a small box gets two
    /// rows of blocks. `strength` 0 gives blocks 0.6 times as big, never under 8 pixels.
    static func pixelBlock(short: Int, strength: Double) -> Int {
        let s = Layout.clamp(strength, 0, 1)
        let coarse = max(short / 6, min(short / 2, lineBlock))
        return max(8, Int((Double(coarse) * (0.6 + 0.4 * s)).rounded()))
    }

    mutating func averageBlocks(in r: PixelRect, block: Int) {
        var by = r.y
        while by < r.y + r.height {
            let bh = min(block, r.y + r.height - by)
            var bx = r.x
            while bx < r.x + r.width {
                let bw = min(block, r.x + r.width - bx)
                var sum = SIMD4<Int>(repeating: 0)
                for y in by..<(by + bh) {
                    var i = (y * width + bx) * 4
                    for _ in 0..<bw {
                        sum &+= SIMD4(Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]), Int(bytes[i + 3]))
                        i += 4
                    }
                }
                let count = bw * bh
                let avg = (sum &+ SIMD4(repeating: count / 2)) / SIMD4(repeating: count)
                for y in by..<(by + bh) {
                    var i = (y * width + bx) * 4
                    for _ in 0..<bw {
                        for c in 0..<4 { bytes[i + c] = UInt8(avg[c]) }
                        i += 4
                    }
                }
                bx += bw
            }
            by += bh
        }
    }
}
