import Foundation

extension PixelBuffer {
    /// A flat wash over the whole rect. A text smear uses this so the line stays a line, with the ground still showing
    /// through. Pixels are premultiplied, so the color goes in at full alpha.
    mutating func wash(_ rect: PixelRect, rgb: UInt32, opacity: Double) {
        guard opacity > 0, let r = clamped(rect) else { return }
        let color: [Int] = [Int((rgb >> 16) & 0xFF), Int((rgb >> 8) & 0xFF), Int(rgb & 0xFF), 255]
        let weight = Int((min(max(opacity, 0), 1) * 256).rounded())
        guard weight > 0 else { return }
        let rowBytes = width * 4
        let keep = 256 - weight
        bytes.withUnsafeMutableBufferPointer { pixels in
            for j in 0..<r.height {
                let row = (r.y + j) * rowBytes + r.x * 4
                for i in 0..<r.width {
                    let o = row + i * 4
                    for c in 0..<4 {
                        pixels[o + c] = UInt8((Int(pixels[o + c]) * keep + color[c] * weight + 128) >> 8)
                    }
                }
            }
        }
    }
}
