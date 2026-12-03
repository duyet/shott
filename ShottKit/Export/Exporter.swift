import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ExporterError: Error, Equatable {
    case noDestination
    case encodingFailed
}

enum Exporter {
    /// The PNG bytes of `image`. Throws when the encoder cannot be made or fails, so a caller shows its own failure.
    static func pngData(_ image: CGImage) throws -> Data {
        try encode(image, as: .png)
    }

    /// The JPEG bytes of `image`. JPEG has no alpha, so the image is flattened onto white first.
    static func jpegData(_ image: CGImage) throws -> Data {
        guard
            let ctx = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: Raster.srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )
        else { throw ExporterError.encodingFailed }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(bounds)
        ctx.draw(image, in: bounds)
        guard let flat = ctx.makeImage() else { throw ExporterError.encodingFailed }
        return try encode(flat, as: .jpeg, options: [kCGImageDestinationLossyCompressionQuality: 0.8])
    }

    private static func encode(_ image: CGImage, as type: UTType, options: [CFString: Any]? = nil) throws -> Data {
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                data as CFMutableData, type.identifier as CFString, 1, nil)
        else {
            throw ExporterError.noDestination
        }
        CGImageDestinationAddImage(destination, image, options as CFDictionary?)
        guard CGImageDestinationFinalize(destination) else { throw ExporterError.encodingFailed }
        return data as Data
    }
}
