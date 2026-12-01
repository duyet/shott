import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Shott

struct ImageLoaderTests {
    static func pngData(width: Int, height: Int) -> Data {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 0.9, green: 0.3, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let out = NSMutableData()
        let destination = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return out as Data
    }

    static func provider(for data: Data) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { completion in
            completion(data, nil)
            return nil
        }
        return provider
    }

    @Test func decodeKeepsPixelSize() throws {
        let image = try ImageLoader.decode(Self.pngData(width: 120, height: 240))
        #expect(image.width == 120)
        #expect(image.height == 240)
    }

    @Test func decodeCapsTheLongestSide() throws {
        let image = try ImageLoader.decode(Self.pngData(width: 120, height: 240), maxPixel: 60)
        #expect(image.height == 60)
        #expect(image.width == 30)
    }

    @Test func decodeNeverUpscales() throws {
        let image = try ImageLoader.decode(Self.pngData(width: 120, height: 240), maxPixel: 1000)
        #expect(image.height == 240)
    }

    @Test func decodeRejectsNonImageData() {
        #expect(throws: ImageLoadError.undecodable) {
            try ImageLoader.decode(Data("not an image".utf8))
        }
    }

    @Test @MainActor func loadReadsAnImageFromAShareItem() async throws {
        let provider = Self.provider(for: Self.pngData(width: 90, height: 160))
        let image = try await ImageLoader.load(from: [provider], maxPixel: 80)
        #expect(image.height == 80)
        #expect(image.width == 45)
    }

    @Test @MainActor func loadSkipsItemsWithoutAnImage() async throws {
        let text = NSItemProvider(object: "hello" as NSString)
        let image = try await ImageLoader.load(from: [text, Self.provider(for: Self.pngData(width: 10, height: 20))])
        #expect(image.width == 10)
    }

    @Test @MainActor func loadThrowsWhenNothingIsAnImage() async {
        let text = NSItemProvider(object: "hello" as NSString)
        await #expect(throws: ImageLoadError.noImage) {
            try await ImageLoader.load(from: [text])
        }
    }
}
