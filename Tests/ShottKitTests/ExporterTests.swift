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
}
