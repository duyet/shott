import Foundation

extension PixelBuffer {
    /// Covers `rect` with its surroundings. A flat ground around it gets one color. Otherwise the 1px ring just
    /// outside is blended: a row-wise left/right lerp and a column-wise top/bottom lerp, weighted toward the shorter
    /// span because that span's border pixels are closer to the pixel being filled.
    mutating func erase(_ rect: PixelRect) {
        guard let r = clamped(rect) else { return }
        // Most covered things sit on a flat ground (a bubble, a card, a page). Filling with that one color leaves
        // no trace; the blend below is for busy surroundings.
        if let ground = dominantSurrounding(r) {
            fill(r, with: ground)
            return
        }
        let hasLeft = r.x > 0
        let hasRight = r.x + r.width < width
        let hasTop = r.y > 0
        let hasBottom = r.y + r.height < height
        let hasRows = hasLeft || hasRight
        let hasColumns = hasTop || hasBottom

        // The box covers the whole buffer, so there is nothing around it to fill from. Reading the box itself (a mean
        // color, say) would leave a trace of what it hides, so the fill is a flat gray that depends on no pixel.
        guard hasRows || hasColumns else {
            fill(r, with: Self.groundless)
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

    /// What an erase leaves when it has no surroundings to copy: the neutral gray of `RedactTint.gray`, opaque.
    static let groundless: SIMD4<Float> = {
        let rgb = RedactTint.gray.rgb
        return SIMD4(Float((rgb >> 16) & 0xFF), Float((rgb >> 8) & 0xFF), Float(rgb & 0xFF), 255)
    }()

    /// The color most of a thin ring around `r` shares, when at least 60% of the ring is that color (within a small
    /// tolerance). nil when the surroundings are busy or there is no ring.
    func dominantSurrounding(_ r: PixelRect) -> SIMD4<Float>? {
        var counts: [UInt32: (count: Int, sum: SIMD4<Float>)] = [:]
        var total = 0
        func sample(_ x: Int, _ y: Int) {
            guard x >= 0, y >= 0, x < width, y < height else { return }
            let p = pixel(x, y)
            let key =
                (UInt32(p[0]) >> 4) << 12 | (UInt32(p[1]) >> 4) << 8 | (UInt32(p[2]) >> 4) << 4 | UInt32(p[3]) >> 4
            let entry = counts[key] ?? (0, .zero)
            counts[key] = (entry.count + 1, entry.sum + p)
            total += 1
        }
        for d in 1...3 {
            for x in (r.x - d)..<(r.x + r.width + d) {
                sample(x, r.y - d)
                sample(x, r.y + r.height - 1 + d)
            }
            for y in r.y..<(r.y + r.height) {
                sample(r.x - d, y)
                sample(r.x + r.width - 1 + d, y)
            }
        }
        guard total > 0, let top = counts.values.max(by: { $0.count < $1.count }),
            Double(top.count) >= 0.6 * Double(total)
        else { return nil }
        return top.sum / Float(top.count)
    }

    mutating func fill(_ r: PixelRect, with color: SIMD4<Float>) {
        for j in 0..<r.height {
            for i in 0..<r.width { setPixel(r.x + i, r.y + j, color) }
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
