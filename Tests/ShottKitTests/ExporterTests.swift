import Foundation
import ImageIO
import Testing
@testable import Shott

struct ExporterTests {
    @Test func pngDataDecodesBackToTheSameSize() throws {
        let image = RenderFixture.image(width: 37, height: 21)
        let data = try Exporter.pngData(image)
        #expect(Array(data.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(decoded.width == 37 && decoded.height == 21)
    }

    /// JPEG has no alpha, so a transparent pixel must come out white, not black.
    @Test func jpegDataFlattensTransparencyOntoWhite() throws {
        let ctx = try Raster.makeContext(width: 16, height: 16)
        let image = try Raster.finish(ctx)

        let data = try Exporter.jpegData(image)

        #expect(Array(data.prefix(2)) == [0xFF, 0xD8])
        let decoded = try ImageLoader.decode(data)
        #expect(decoded.width == 16 && decoded.height == 16)
        let pixel = PixelGrid(decoded).pixel(8, 8)
        #expect(pixel.r > 240 && pixel.g > 240 && pixel.b > 240)
    }
}
