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
    static func decode(_ data: Data, maxPixel: Int? = nil, pixelBudget: Int = maxPixelCount) throws -> CGImage {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        else {
            throw ImageLoadError.undecodable
        }
        return try decode(source, maxPixel: maxPixel, pixelBudget: pixelBudget)
    }

    static func decode(
        contentsOf url: URL, maxPixel: Int? = nil, pixelBudget: Int = maxPixelCount
    ) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else {
            throw ImageLoadError.undecodable
        }
        return try decode(source, maxPixel: maxPixel, pixelBudget: pixelBudget)
    }

    private static func decode(_ source: CGImageSource, maxPixel: Int?, pixelBudget: Int) throws -> CGImage {
        guard let size = pixelSize(of: source) else { throw ImageLoadError.undecodable }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longSide(
                width: size.width, height: size.height, maxPixel: maxPixel, pixelBudget: pixelBudget),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ImageLoadError.undecodable
        }
        return image
    }

    /// The pixel size in an image's header, without decoding the pixels.
    static func pixelSize(of source: CGImageSource) -> PixelSize? {
        guard CGImageSourceGetCount(source) > 0,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return PixelSize(width: width, height: height)
    }

    /// At most this many pixels are decoded. A tall scrolling screenshot fits whole; a 48 MP photo or a huge panorama
    /// is scaled down so rendering never runs out of memory.
    static let maxPixelCount = 36_000_000

    /// The budget in the share extension, which iOS ends at about 120 MB. Burning a box in holds three copies of the
    /// picture, 72 MB at this size. An iPhone or iPad screenshot is under it and keeps every pixel. A 12 MP photo
    /// is scaled down, and a tall scrolling capture stays wider than a cap on its long side would leave it.
    static let extensionPixelCount = 6_000_000

    /// The fewest pixels one screenshot of several is decoded at, about a full iPhone screenshot, so its words stay
    /// readable however many share an edit.
    static let sharedPixelFloor = 3_500_000

    /// The pixels each of `count` screenshots in one edit may decode at: an even share of `budget`, never under
    /// `sharedPixelFloor` or over `budget`.
    static func pixelBudget(sharing budget: Int = maxPixelCount, among count: Int) -> Int {
        min(budget, max(budget / max(count, 1), sharedPixelFloor))
    }

    /// The long side to decode at: the caller's cap, then the pixel budget, never larger than the image.
    static func longSide(width: Int, height: Int, maxPixel: Int?, pixelBudget: Int = maxPixelCount) -> Int {
        let longest = max(width, height)
        var side = min(longest, maxPixel ?? longest)
        let count = Double(width) * Double(height)
        if count > Double(pixelBudget) {
            side = min(side, Int(Double(longest) * (Double(pixelBudget) / count).squareRoot()))
        }
        return max(side, 1)
    }

    /// Tries each provider in order, and within a provider each way it offers an image: its image representations,
    /// then a file URL, then a `UIImage` object. One that fails to decode does not end the search.
    @MainActor
    static func load(from providers: [NSItemProvider], pixelBudget: Int = maxPixelCount) async throws -> CGImage {
        for provider in providers {
            if let image = await load(from: provider, pixelBudget: pixelBudget) {
                return image
            }
        }
        throw ImageLoadError.noImage
    }

    @MainActor
    private static func load(from provider: NSItemProvider, pixelBudget: Int) async -> CGImage? {
        for typeID in provider.registeredTypeIdentifiers where UTType(typeID)?.conforms(to: .image) == true {
            let image = try? await loadData(from: provider, typeID: typeID, pixelBudget: pixelBudget)
            if let image { return image }
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
            let image = try? await loadFile(from: provider, pixelBudget: pixelBudget)
        {
            return image
        }
        if provider.canLoadObject(ofClass: UIImage.self),
            let image = try? await loadObject(from: provider, pixelBudget: pixelBudget)
        {
            return image
        }
        return nil
    }

    @MainActor
    private static func loadData(
        from provider: NSItemProvider, typeID: String, pixelBudget: Int
    ) async throws -> CGImage {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: typeID) { data, error in
                continuation.resume(
                    with: Result {
                        guard let data else { throw error ?? ImageLoadError.noImage }
                        return try decode(data, pixelBudget: pixelBudget)
                    })
            }
        }
    }

    @MainActor
    private static func loadFile(from provider: NSItemProvider, pixelBudget: Int) async throws -> CGImage {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadObject(ofClass: URL.self) { url, error in
                continuation.resume(
                    with: Result {
                        guard let url else { throw error ?? ImageLoadError.noImage }
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        return try decode(contentsOf: url, pixelBudget: pixelBudget)
                    })
            }
        }
    }

    @MainActor
    private static func loadObject(from provider: NSItemProvider, pixelBudget: Int) async throws -> CGImage {
        try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadObject(ofClass: UIImage.self) { object, error in
                continuation.resume(
                    with: Result {
                        guard let image = object as? UIImage,
                            let cgImage = upright(image, pixelBudget: pixelBudget)
                        else { throw error ?? ImageLoadError.noImage }
                        return cgImage
                    })
            }
        }
    }

    /// A `UIImage` turned upright and held to the same budget as every other way in. It is drawn at one pixel per
    /// point in the standard range, so a wide-color 3x image does not cost four times the memory.
    static func upright(_ image: UIImage, pixelBudget: Int = maxPixelCount) -> CGImage? {
        let width = Int((image.size.width * image.scale).rounded())
        let height = Int((image.size.height * image.scale).rounded())
        guard width > 0, height > 0 else { return nil }
        let side = longSide(width: width, height: height, maxPixel: nil, pixelBudget: pixelBudget)
        if side >= max(width, height), image.imageOrientation == .up, let cgImage = image.cgImage { return cgImage }
        let ratio = Double(side) / Double(max(width, height))
        let size = CGSize(
            width: max(1, (Double(width) * ratio).rounded()), height: max(1, (Double(height) * ratio).rounded()))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }.cgImage
    }
}
