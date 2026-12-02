import Foundation

extension PixelBuffer {
    /// Blurs `rect` with three box passes, which approach a Gaussian. Only pixels inside the rect are read or
    /// written, so nothing outside bleeds in and nothing outside changes. The radius grows with the rect's short
    /// side, so a line of text is smeared well past its own height and cannot be read back.
    mutating func blur(_ rect: PixelRect) {
        guard let r = clamped(rect), r.width > 1, r.height > 1 else { return }
        let radius = max(6, min(r.width, r.height) / 3)
        var region = [SIMD4<Float>](repeating: .zero, count: r.width * r.height)
        for y in 0..<r.height {
            for x in 0..<r.width {
                region[y * r.width + x] = pixel(r.x + x, r.y + y)
            }
        }
        for _ in 0..<3 {
            Self.boxPass(&region, width: r.width, height: r.height, radius: radius, horizontal: true)
            Self.boxPass(&region, width: r.width, height: r.height, radius: radius, horizontal: false)
        }
        for y in 0..<r.height {
            for x in 0..<r.width {
                setPixel(r.x + x, r.y + y, region[y * r.width + x])
            }
        }
    }

    /// A running-sum box blur along rows or columns. Edges clamp, so the rect's border pixels repeat.
    private static func boxPass(
        _ region: inout [SIMD4<Float>], width: Int, height: Int, radius: Int, horizontal: Bool
    ) {
        let lines = horizontal ? height : width
        let length = horizontal ? width : height
        let span = Float(2 * radius + 1)
        var line = [SIMD4<Float>](repeating: .zero, count: length)
        for l in 0..<lines {
            func index(_ i: Int) -> Int { horizontal ? l * width + i : i * width + l }
            for i in 0..<length { line[i] = region[index(i)] }
            var sum = SIMD4<Float>.zero
            for k in -radius...radius { sum += line[min(max(k, 0), length - 1)] }
            for i in 0..<length {
                region[index(i)] = sum / span
                sum += line[min(i + radius + 1, length - 1)] - line[max(i - radius, 0)]
            }
        }
    }
}
