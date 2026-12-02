import Foundation

extension PixelBuffer {
    /// Washes `rect` with a color at `opacity`, as a pill: the corners round by half the short side and their edge
    /// is anti-aliased. Pixels are premultiplied, so the color goes in at full alpha. Only the rounded ends need the
    /// distance math; the rest of each row blends with one fixed weight.
    mutating func tint(_ rect: PixelRect, rgb: UInt32, opacity: Double) {
        guard let r = clamped(rect) else { return }
        let color: [Int] = [Int((rgb >> 16) & 0xFF), Int((rgb >> 8) & 0xFF), Int(rgb & 0xFF), 255]
        let radius = Float(min(r.width, r.height)) / 2
        let full = Int((opacity * 256).rounded())
        let rowBytes = width * 4
        let ends = Int(radius.rounded(.up))
        bytes.withUnsafeMutableBufferPointer { pixels in
            func blend(_ o: Int, _ weight: Int) {
                for c in 0..<4 {
                    pixels[o + c] = UInt8((Int(pixels[o + c]) * (256 - weight) + color[c] * weight + 128) >> 8)
                }
            }
            for j in 0..<r.height {
                let y = Float(j) + 0.5
                let dy = max(radius - y, y - (Float(r.height) - radius), 0)
                let row = (r.y + j) * rowBytes + r.x * 4
                for i in 0..<r.width {
                    let weight: Int
                    if i >= ends, i < r.width - ends, dy == 0 {
                        weight = full
                    } else {
                        let x = Float(i) + 0.5
                        let dx = max(radius - x, x - (Float(r.width) - radius), 0)
                        // 1 inside the pill, 0 outside, a one-pixel ramp on the rounded edge.
                        let coverage = min(max(radius - (dx * dx + dy * dy).squareRoot() + 0.5, 0), 1)
                        weight = Int((Float(full) * coverage).rounded())
                    }
                    if weight > 0 { blend(row + i * 4, weight) }
                }
            }
        }
    }
}
