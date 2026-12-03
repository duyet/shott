import CoreGraphics
import CoreImage

/// A bitmap the system would not give. It is thrown, never a crash: the caller shows its failure.
enum RasterError: Error, Equatable {
    case cannotAllocate(width: Int, height: Int)
    case cannotReadBack
    case noBackingStore
}

/// Shared bitmap helpers. Everything here is synchronous and safe to call from any thread.
enum Raster {
    /// One context for every blur, so Metal pipelines and caches are built once.
    nonisolated(unsafe) static let ciContext = CIContext()

    static var srgb: CGColorSpace { CGColorSpace(name: CGColorSpace.sRGB)! }

    static func makeContext(width: Int, height: Int) throws -> CGContext {
        guard
            let ctx = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else {
            throw RasterError.cannotAllocate(width: width, height: height)
        }
        ctx.interpolationQuality = .high
        return ctx
    }

    static func finish(_ ctx: CGContext) throws -> CGImage {
        guard let image = ctx.makeImage() else { throw RasterError.cannotReadBack }
        return image
    }

    static func scaled(_ image: CGImage, to size: PixelSize) throws -> CGImage {
        if image.width == size.width && image.height == size.height { return image }
        let ctx = try makeContext(width: size.width, height: size.height)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        return try finish(ctx)
    }

    static func blurred(_ image: CGImage, sigma: Double) -> CGImage {
        guard sigma > 0.3 else { return image }
        let input = CIImage(cgImage: image)
        let output = input.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: input.extent)
        return ciContext.createCGImage(output, from: input.extent, format: .RGBA8, colorSpace: srgb) ?? image
    }

    static func color(_ c: RGBA, alpha: Double = 1) -> CGColor {
        CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: c.a * alpha)
    }

    static func roundedPath(_ rect: CGRect, radius: Double) -> CGPath {
        let r = min(max(radius, 0), min(rect.width, rect.height) / 2)
        return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }
}
