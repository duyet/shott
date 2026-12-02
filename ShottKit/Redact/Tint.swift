import Foundation

extension PixelBuffer {
    /// Washes `rect` with a color at `opacity`, as a pill: the corners round by half the short side and their edge
    /// is anti-aliased. Pixels are premultiplied, so the color goes in at full alpha.
    mutating func tint(_ rect: PixelRect, rgb: UInt32, opacity: Double) {
        guard let r = clamped(rect) else { return }
        let color = SIMD4<Float>(
            Float((rgb >> 16) & 0xFF), Float((rgb >> 8) & 0xFF), Float(rgb & 0xFF), 255)
        let radius = Float(min(r.width, r.height)) / 2
        let strength = Float(opacity)
        let rowBytes = width * 4
        bytes.withUnsafeMutableBufferPointer { pixels in
            for j in 0..<r.height {
                let y = Float(j) + 0.5
                let dy = max(radius - y, y - (Float(r.height) - radius), 0)
                for i in 0..<r.width {
                    let x = Float(i) + 0.5
                    let dx = max(radius - x, x - (Float(r.width) - radius), 0)
                    // 1 inside the pill, 0 outside, a one-pixel ramp on the rounded edge.
                    let coverage = min(max(radius - (dx * dx + dy * dy).squareRoot() + 0.5, 0), 1)
                    guard coverage > 0 else { continue }
                    let a = strength * coverage
                    let o = (r.y + j) * rowBytes + (r.x + i) * 4
                    for c in 0..<4 {
                        let mixed = Float(pixels[o + c]) * (1 - a) + color[c] * a
                        pixels[o + c] = UInt8(min(max(mixed + 0.5, 0), 255))
                    }
                }
            }
        }
    }
}
