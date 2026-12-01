import Foundation

extension PixelBuffer {
    /// Fills `rect` from the 1px ring just outside it: a row-wise left/right lerp and a
    /// column-wise top/bottom lerp, weighted toward the shorter span because that span's
    /// border pixels are closer to the pixel being filled.
    mutating func erase(_ rect: PixelRect) {
        guard let r = clamped(rect) else { return }
        let hasLeft = r.x > 0
        let hasRight = r.x + r.width < width
        let hasTop = r.y > 0
        let hasBottom = r.y + r.height < height
        let hasRows = hasLeft || hasRight
        let hasColumns = hasTop || hasBottom

        guard hasRows || hasColumns else {
            averageBlocks(in: r, block: max(r.width, r.height))
            return
        }

        let left = hasLeft ? (0..<r.height).map { pixel(r.x - 1, r.y + $0) } : []
        let right = hasRight ? (0..<r.height).map { pixel(r.x + r.width, r.y + $0) } : []
        let top = hasTop ? (0..<r.width).map { pixel(r.x + $0, r.y - 1) } : []
        let bottom = hasBottom ? (0..<r.width).map { pixel(r.x + $0, r.y + r.height) } : []

        let rowWeight = Float(r.height) / Float(r.width + r.height)
        for j in 0..<r.height {
            for i in 0..<r.width {
                let horizontal: SIMD4<Float>? =
                    hasRows
                    ? lerp(hasLeft ? left[j] : nil, hasRight ? right[j] : nil, Float(i + 1) / Float(r.width + 1))
                    : nil
                let vertical: SIMD4<Float>? =
                    hasColumns
                    ? lerp(hasTop ? top[i] : nil, hasBottom ? bottom[i] : nil, Float(j + 1) / Float(r.height + 1))
                    : nil
                let value: SIMD4<Float>
                switch (horizontal, vertical) {
                case let (h?, v?): value = h * rowWeight + v * (1 - rowWeight)
                case let (h?, nil): value = h
                case let (nil, v?): value = v
                case (nil, nil): continue
                }
                setPixel(r.x + i, r.y + j, value)
            }
        }
    }

    private func lerp(_ a: SIMD4<Float>?, _ b: SIMD4<Float>?, _ t: Float) -> SIMD4<Float>? {
        switch (a, b) {
        case let (a?, b?): a + (b - a) * t
        case let (a?, nil): a
        case let (nil, b?): b
        case (nil, nil): nil
        }
    }
}
