import Foundation

extension PixelBuffer {
    /// Blurs `rect` with three box passes, which approach a Gaussian. Only pixels inside the rect are read or
    /// written, so nothing outside bleeds in and nothing outside changes. The radius grows with the rect's short
    /// side, so a line of text is smeared well past its own height and cannot be read back. It works in place,
    /// one row or column at a time, so a full-screen blur fits the share extension's memory.
    mutating func blur(_ rect: PixelRect) {
        guard let r = clamped(rect), r.width > 1, r.height > 1 else { return }
        let radius = max(6, min(r.width, r.height) / 3)
        for _ in 0..<3 {
            boxPass(r, radius: radius, horizontal: true)
            boxPass(r, radius: radius, horizontal: false)
        }
    }

    /// A running-sum box blur along each row or column of `r`. Edges clamp, so the rect's border pixels repeat.
    private mutating func boxPass(_ r: PixelRect, radius: Int, horizontal: Bool) {
        let rowBytes = width * 4
        let lines = horizontal ? r.height : r.width
        let length = horizontal ? r.width : r.height
        // Moving one pixel along the line moves this many bytes.
        let step = horizontal ? 4 : rowBytes
        let span = SIMD4<Int32>(repeating: Int32(2 * radius + 1))
        let half = span / 2
        var line = [SIMD4<Int32>](repeating: .zero, count: length)
        for l in 0..<lines {
            let start = horizontal ? (r.y + l) * rowBytes + r.x * 4 : r.y * rowBytes + (r.x + l) * 4
            for i in 0..<length {
                let o = start + i * step
                line[i] = SIMD4(Int32(bytes[o]), Int32(bytes[o + 1]), Int32(bytes[o + 2]), Int32(bytes[o + 3]))
            }
            var sum = SIMD4<Int32>.zero
            for k in -radius...radius { sum &+= line[min(max(k, 0), length - 1)] }
            for i in 0..<length {
                let average = (sum &+ half) / span
                let o = start + i * step
                for c in 0..<4 { bytes[o + c] = UInt8(clamping: average[c]) }
                sum &+= line[min(i + radius + 1, length - 1)] &- line[max(i - radius, 0)]
            }
        }
    }
}
