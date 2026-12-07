import CoreGraphics
@testable import Shott

enum RenderFixture {
    static let orange = (r: UInt8(230), g: UInt8(120), b: UInt8(60))

    static func image(width: Int, height: Int, color: (r: UInt8, g: UInt8, b: UInt8) = orange, stripes: Bool = false)
        -> CGImage
    {
        let ctx = try! Raster.makeContext(width: width, height: height)
        ctx.setFillColor(
            CGColor(srgbRed: Double(color.r) / 255, green: Double(color.g) / 255, blue: Double(color.b) / 255, alpha: 1)
        )
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        if stripes {
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.8))
            for y in stride(from: 0, to: height, by: 64) {
                ctx.fill(CGRect(x: 0, y: y, width: width, height: 16))
            }
        }
        return try! Raster.finish(ctx)
    }

    /// The one-screenshot layout of a fixture document.
    static func canvas(_ doc: ShotDocument) -> (size: PixelSize, imageRect: CGRect, cardRect: CGRect) {
        Layout.canvas(for: doc.images[0], backdrop: doc.backdrop)
    }

    static func document(width: Int = 100, height: Int = 200, backdrop: Backdrop? = nil, stripes: Bool = false)
        -> ShotDocument
    {
        ShotDocument(source: SourceImage(image(width: width, height: height, stripes: stripes)), backdrop: backdrop)
    }
}

/// Premultiplied RGBA bytes of an image, addressed with a top-left origin.
struct PixelGrid {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init(_ image: CGImage) {
        width = image.width
        height = image.height
        var buffer = [UInt8](repeating: 0, count: image.width * image.height * 4)
        buffer.withUnsafeMutableBytes { raw in
            let ctx = CGContext(
                data: raw.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: Raster.srgb,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        bytes = buffer
    }

    func pixel(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        let i = (y * width + x) * 4
        return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]), Int(bytes[i + 3]))
    }
}
