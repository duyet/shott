import CoreGraphics
import Foundation

/// Premultiplied RGBA8 pixels with row 0 at the top, so indices match PixelRect coordinates.
struct PixelBuffer {
    private(set) var width: Int
    private(set) var height: Int
    var bytes: [UInt8]
    private var colorSpace: CGColorSpace

    private static let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

    init(width: Int, height: Int, bytes: [UInt8]) {
        self.width = width
        self.height = height
        self.bytes = bytes
        self.colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    }

    init?(_ image: CGImage) {
        let w = image.width
        let h = image.height
        guard w > 0, h > 0 else { return nil }
        var spaces: [CGColorSpace] = []
        if let own = image.colorSpace, own.model == .rgb { spaces.append(own) }
        spaces.append(CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB())
        for space in spaces {
            var data = [UInt8](repeating: 0, count: w * h * 4)
            let drawn = data.withUnsafeMutableBytes { raw -> Bool in
                guard
                    let context = CGContext(
                        data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                        bytesPerRow: w * 4, space: space, bitmapInfo: Self.bitmapInfo
                    )
                else { return false }
                context.setBlendMode(.copy)
                context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
                return true
            }
            if drawn {
                width = w
                height = h
                bytes = data
                colorSpace = space
                return
            }
        }
        return nil
    }

    func makeImage() -> CGImage? {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: Self.bitmapInfo), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }

    /// `image` with `patch` drawn over it at `rect` (pixels of `image`, origin top-left). The patch replaces what is
    /// under it, with no blending. With `parts`, only those rects of `image` take the patch. Nil when the bitmap
    /// cannot be made.
    static func composite(
        _ patch: CGImage, over image: CGImage, at rect: PixelRect, only parts: [PixelRect]? = nil
    ) -> CGImage? {
        guard let space = patch.colorSpace,
            let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: bitmapInfo)
        else { return nil }
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        if let parts {
            // Whole pixels, so the clip has no soft edge.
            context.setShouldAntialias(false)
            context.clip(
                to: parts.map {
                    CGRect(x: $0.x, y: image.height - $0.y - $0.height, width: $0.width, height: $0.height)
                })
        }
        context.draw(
            patch,
            in: CGRect(x: rect.x, y: image.height - rect.y - rect.height, width: rect.width, height: rect.height))
        return context.makeImage()
    }

    /// The part of `rect` inside the image, or nil when nothing is left.
    func clamped(_ rect: PixelRect) -> PixelRect? {
        let x0 = max(rect.x, 0)
        let y0 = max(rect.y, 0)
        let x1 = min(rect.x + rect.width, width)
        let y1 = min(rect.y + rect.height, height)
        guard x1 > x0, y1 > y0 else { return nil }
        return PixelRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    func pixel(_ x: Int, _ y: Int) -> SIMD4<Float> {
        let i = (y * width + x) * 4
        return SIMD4(Float(bytes[i]), Float(bytes[i + 1]), Float(bytes[i + 2]), Float(bytes[i + 3]))
    }

    mutating func setPixel(_ x: Int, _ y: Int, _ value: SIMD4<Float>) {
        let i = (y * width + x) * 4
        for c in 0..<4 {
            bytes[i + c] = UInt8(max(0, min(255, value[c] + 0.5)))
        }
    }

    /// One clockwise quarter turn. Row 0 stays the top, matching `PixelRect`. `(x, y)` moves to `(H - 1 - y, x)`.
    mutating func rotateClockwise() {
        let srcW = width
        let srcH = height
        let dstW = srcH
        let dstH = srcW
        var next = [UInt8](repeating: 0, count: dstW * dstH * 4)
        next.withUnsafeMutableBytes { dstRaw in
            bytes.withUnsafeBytes { srcRaw in
                guard let src = srcRaw.baseAddress, let dst = dstRaw.baseAddress else { return }
                let s = src.bindMemory(to: UInt8.self, capacity: srcW * srcH * 4)
                let d = dst.bindMemory(to: UInt8.self, capacity: dstW * dstH * 4)
                for y in 0..<srcH {
                    for x in 0..<srcW {
                        let from = (y * srcW + x) * 4
                        let to = (x * dstW + (srcH - 1 - y)) * 4
                        d[to] = s[from]
                        d[to + 1] = s[from + 1]
                        d[to + 2] = s[from + 2]
                        d[to + 3] = s[from + 3]
                    }
                }
            }
        }
        bytes = next
        width = dstW
        height = dstH
    }
}
