import Foundation

extension PixelBuffer {
    /// Rounds a blurred band. Outside the rounded corners the pixels become what lies just beside the rect on the same
    /// row, which was never hidden, so the corner reads as the ground again. Nothing from inside the rect is brought
    /// back. A side that sits on the image edge has nothing beside it and stays as it is.
    mutating func roundCorners(_ rect: PixelRect, cornerRadius: Double) {
        guard let r = clamped(rect) else { return }
        let radius = Float(Layout.clamp(cornerRadius, 0, Double(min(r.width, r.height)) / 2))
        let ends = Int(radius.rounded(.up))
        guard ends > 0 else { return }
        for j in 0..<r.height {
            let y = Float(j) + 0.5
            let dy = max(radius - y, y - (Float(r.height) - radius), 0)
            guard dy > 0 else { continue }
            for i in 0..<r.width where i < ends || i >= r.width - ends {
                let x = Float(i) + 0.5
                let dx = max(radius - x, x - (Float(r.width) - radius), 0)
                let coverage = min(max(radius - (dx * dx + dy * dy).squareRoot() + 0.5, 0), 1)
                let beside = i < ends ? r.x - 1 : r.x + r.width
                guard coverage < 1, beside >= 0, beside < width else { continue }
                let inside = pixel(r.x + i, r.y + j)
                setPixel(r.x + i, r.y + j, inside * coverage + pixel(beside, r.y + j) * (1 - coverage))
            }
        }
    }

    /// A wash over the rect, with the ground still showing through. Pixels are premultiplied, so the color goes in at
    /// full alpha. `cornerRadius` rounds the corners with a one-pixel soft edge, and 0 keeps the rect flat. Only the
    /// corner pixels need the distance math. The rest blend with one fixed weight.
    mutating func wash(_ rect: PixelRect, rgb: UInt32, opacity: Double, cornerRadius: Double = 0) {
        guard opacity > 0, let r = clamped(rect) else { return }
        let color: [Int] = [Int((rgb >> 16) & 0xFF), Int((rgb >> 8) & 0xFF), Int(rgb & 0xFF), 255]
        let full = Int((Layout.clamp(opacity, 0, 1) * 256).rounded())
        guard full > 0 else { return }
        let rowBytes = width * 4
        let radius = Float(Layout.clamp(cornerRadius, 0, Double(min(r.width, r.height)) / 2))
        let ends = Int(radius.rounded(.up))
        bytes.withUnsafeMutableBufferPointer { pixels in
            for j in 0..<r.height {
                let row = (r.y + j) * rowBytes + r.x * 4
                let y = Float(j) + 0.5
                let dy = max(radius - y, y - (Float(r.height) - radius), 0)
                for i in 0..<r.width {
                    var weight = full
                    if dy > 0, i < ends || i >= r.width - ends {
                        let x = Float(i) + 0.5
                        let dx = max(radius - x, x - (Float(r.width) - radius), 0)
                        let coverage = min(max(radius - (dx * dx + dy * dy).squareRoot() + 0.5, 0), 1)
                        weight = Int((Float(full) * coverage).rounded())
                        if weight == 0 { continue }
                    }
                    let keep = 256 - weight
                    let o = row + i * 4
                    for c in 0..<4 {
                        pixels[o + c] = UInt8((Int(pixels[o + c]) * keep + color[c] * weight + 128) >> 8)
                    }
                }
            }
        }
    }
}
