import Foundation

extension PixelBuffer {
    /// Replaces `rect` with block averages. Small regions get a second, coarser pass so
    /// a few big blocks remain instead of a recoverable mosaic of tiny ones.
    mutating func pixelate(_ rect: PixelRect) {
        guard let r = clamped(rect) else { return }
        let short = min(r.width, r.height)
        let block = max(8, short / 6)
        averageBlocks(in: r, block: block)
        if short < 64 { averageBlocks(in: r, block: block * 2) }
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
