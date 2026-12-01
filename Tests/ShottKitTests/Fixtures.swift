import CoreGraphics
import CoreImage
import CoreText
import Foundation

enum Fixtures {
    static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Opaque RGB image built byte by byte, so expected values are exact.
    static func image(width: Int, height: Int, pixel: (Int, Int) -> (UInt8, UInt8, UInt8)) -> CGImage {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let (r, g, b) = pixel(x, y)
                let i = (y * width + x) * 4
                bytes[i] = r; bytes[i + 1] = g; bytes[i + 2] = b
            }
        }
        return make(width: width, height: height, bytes: bytes)
    }

    static func make(width: Int, height: Int, bytes: [UInt8]) -> CGImage {
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: srgb, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!
    }

    /// r follows x, g follows y, b = 255 - r: linear in both axes, so bilinear fill is exact.
    static func gradient(width: Int, height: Int) -> CGImage {
        image(width: width, height: height) { x, y in
            let r = UInt8(x * 255 / (width - 1))
            return (r, UInt8(y * 255 / (height - 1)), 255 - r)
        }
    }

    static func solid(width: Int, height: Int, _ color: (UInt8, UInt8, UInt8)) -> CGImage {
        image(width: width, height: height) { _, _ in color }
    }

    /// Deterministic pseudo-random pixels, so every block of a pixelate has something to average.
    static func noise(width: Int, height: Int) -> CGImage {
        var state: UInt32 = 12345
        func next() -> UInt8 {
            state = state &* 1664525 &+ 1013904223
            return UInt8(truncatingIfNeeded: state >> 24)
        }
        return image(width: width, height: height) { _, _ in (next(), next(), next()) }
    }

    /// Black system-style text on `background`, one line per entry, top to bottom.
    static func text(
        _ lines: [String], width: Int, height: Int, fontSize: CGFloat,
        background: (UInt8, UInt8, UInt8) = (255, 255, 255)
    ) -> CGImage {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(
            red: CGFloat(background.0) / 255, green: CGFloat(background.1) / 255,
            blue: CGFloat(background.2) / 255, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: CGColor(gray: 0, alpha: 1),
        ]
        for (i, line) in lines.enumerated() {
            let attributed = CFAttributedStringCreate(nil, line as CFString, attributes as CFDictionary)!
            let ctLine = CTLineCreateWithAttributedString(attributed)
            context.textPosition = CGPoint(x: 40, y: CGFloat(height) - 30 - fontSize * (1 + 1.4 * CGFloat(i)))
            CTLineDraw(ctLine, context)
        }
        return context.makeImage()!
    }

    static func qr(_ payload: String, module: Int = 10, quiet: Int = 4) -> CGImage {
        let filter = CIFilter(name: "CIQRCodeGenerator")!
        filter.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        let output = filter.outputImage!
        let small = CIContext().createCGImage(output, from: output.extent)!
        let modules = small.width
        let side = (modules + 2 * quiet) * module
        let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.interpolationQuality = .none
        context.draw(
            small, in: CGRect(x: quiet * module, y: quiet * module, width: modules * module, height: modules * module))
        return context.makeImage()!
    }

    /// RGBA bytes, row 0 = top.
    static func pixels(_ image: CGImage) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        bytes.withUnsafeMutableBytes { raw in
            let context = CGContext(
                data: raw.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.setBlendMode(.copy)
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return bytes
    }
}
