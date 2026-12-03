import CoreGraphics
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

enum ImageLoadError: Error, Equatable {
    case noImage
    case undecodable
}

/// Turns share-sheet items, intent files and photo data into a `CGImage`, capping the longest side so extensions stay under their memory limit.
enum ImageLoader {
    static func decode(_ data: Data, maxPixel: Int? = nil) throws -> CGImage {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        else {
            throw ImageLoadError.undecodable
        }
        return try decode(source, maxPixel: maxPixel)
    }

    static func decode(contentsOf url: URL, maxPixel: Int? = nil) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else {
            throw ImageLoadError.undecodable
        }
        return try decode(source, maxPixel: maxPixel)
    }

    private static func decode(_ source: CGImageSource, maxPixel: Int?) throws -> CGImage {
        guard CGImageSourceGetCount(source) > 0,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { throw ImageLoadError.undecodable }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longSide(width: width, height: height, maxPixel: maxPixel),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ImageLoadError.undecodable
        }
        return image
    }

    /// At most this many pixels are decoded. A tall scrolling screenshot fits whole; a 48 MP photo or a huge panorama
    /// is scaled down so rendering never runs out of memory.
    static let maxPixelCount = 36_000_000

    /// The long side to decode at: the caller's cap, then the pixel budget, never larger than the image.
    static func longSide(width: Int, height: Int, maxPixel: Int?) -> Int {
        let longest = max(width, height)
        var side = min(longest, maxPixel ?? longest)
        let count = Double(width) * Double(height)
        if count > Double(maxPixelCount) {
            side = min(side, Int(Double(longest) * (Double(maxPixelCount) / count).squareRoot()))
        }
        return max(side, 1)
    }

    /// Tries each provider in order: raw image data first, then a file URL, then a `UIImage` object.
    @MainActor
    static func load(from providers: [NSItemProvider], maxPixel: Int? = nil) async throws -> CGImage {
        for provider in providers {
            if let image = try await load(from: provider, maxPixel: maxPixel) { return image }
        }
        throw ImageLoadError.noImage
    }

    @MainActor
    private static func load(from provider: NSItemProvider, maxPixel: Int?) async throws -> CGImage? {
        if let typeID = provider.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: .image) == true }) {
            return try await withCheckedThrowingContinuation { continuation in
                provider.loadDataRepresentation(forTypeIdentifier: typeID) { data, error in
                    continuation.resume(
                        with: Result {
                            guard let data else { throw error ?? ImageLoadError.noImage }
                            return try decode(data, maxPixel: maxPixel)
                        })
                }
            }
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            return try await withCheckedThrowingContinuation { continuation in
                provider.loadObject(ofClass: URL.self) { url, error in
                    continuation.resume(
                        with: Result {
                            guard let url else { throw error ?? ImageLoadError.noImage }
                            let scoped = url.startAccessingSecurityScopedResource()
                            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                            return try decode(contentsOf: url, maxPixel: maxPixel)
                        })
                }
            }
        }
        if provider.canLoadObject(ofClass: UIImage.self) {
            return try await withCheckedThrowingContinuation { continuation in
                _ = provider.loadObject(ofClass: UIImage.self) { object, error in
                    continuation.resume(
                        with: Result {
                            guard let image = object as? UIImage, let cgImage = upright(image) else {
                                throw error ?? ImageLoadError.noImage
                            }
                            return cgImage
                        })
                }
            }
        }
        return nil
    }

    private static func upright(_ image: UIImage) -> CGImage? {
        if image.imageOrientation == .up, let cgImage = image.cgImage { return cgImage }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(at: .zero)
        }.cgImage
    }
}
