import Foundation

extension PixelBuffer {
    /// Replaces `rect` with block averages. Small regions get a second, coarser pass so
    /// a few big blocks remain instead of a recoverable mosaic of tiny ones. `strength` 1 gives blocks a sixth of the
    /// short side; lower values give finer blocks, down to a tenth of the short side and never under 8 pixels, so
    /// even the finest setting leaves no word readable.
    mutating func pixelate(_ rect: PixelRect, strength: Double = 1) {
        guard let r = clamped(rect) else { return }
        let short = min(r.width, r.height)
        let block = Self.pixelBlock(short: short, strength: strength)
        averageBlocks(in: r, block: block)
        if short < 64 { averageBlocks(in: r, block: block * 2) }
    }

    /// At full strength exactly `max(8, short / 6)`, so edits saved before the detail level existed look the same.
    static func pixelBlock(short: Int, strength: Double) -> Int {
        let s = min(max(strength, 0), 1)
        return max(8, Int((Double(short / 6) * (0.6 + 0.4 * s)).rounded()))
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
