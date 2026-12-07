import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// The whole export path in one go: what leaves `Renderer.render` must not hold what a box hides.
@Suite(.serialized)
struct RenderExportTests {
    private func words(_ image: CGImage) async throws -> String {
        let rect = PixelRect(x: 0, y: 0, width: image.width, height: image.height)
        return try await TextFinder.recognize(in: image, rect: rect)
            .compactMap { if case .text(let text) = $0 { text } else { nil } }
            .joined(separator: " ").lowercased()
    }

    /// A turned, cropped shot under a backdrop is the hardest case for box placement. The first word is hidden and
    /// the rest of the line is still there to read, so a box in the wrong place or a missing burn shows.
    @Test func aTurnedCroppedShotUnderABackdropHidesTheWordAndKeepsTheRest() async throws {
        let upright = Fixtures.text(["Hello Shott 123"], width: 900, height: 200, fontSize: 72)
        let boxes = try await TextFinder.wordBoxes(in: upright, rect: PixelRect(x: 0, y: 0, width: 900, height: 200))
        let first = try #require(boxes.min { $0.x < $1.x })

        let source = try #require(Orientation.image(upright, quarters: 3))
        var document = ShotDocument(source: SourceImage(source), backdrop: Backdrop(padding: 0.3))
        document.activeImage.quarters = 1
        document.activeImage.crop = PixelRect(x: 10, y: 10, width: 880, height: 180)
        document.activeImage.redactions = [
            Redaction(
                rect: PixelRect(x: 0, y: 0, width: 900, height: 200), style: .blur, target: .text(boxes: [first]),
                strength: 0)
        ]

        let output = try Renderer.render(document, maxPixel: 1200)
        let text = try await words(output)
        #expect(!text.contains("hello"), "the hidden word must not survive the export")
        #expect(text.contains("shot"))
        #expect(text.contains("123"))
    }

    @Test func aDisplayP3ShotKeepsItsColorSpaceAndOnlyTheBoxChanges() throws {
        let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let context = try #require(
            CGContext(
                data: nil, width: 200, height: 120, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(colorSpace: space, components: [0.9, 0.3, 0.2, 1])!)
        context.fill(CGRect(x: 0, y: 0, width: 200, height: 120))
        context.setFillColor(CGColor(colorSpace: space, components: [1, 1, 1, 1])!)
        for x in stride(from: 80, to: 120, by: 8) { context.fill(CGRect(x: x, y: 30, width: 3, height: 60)) }
        let image = try #require(context.makeImage())

        var document = ShotDocument(source: SourceImage(image))
        document.activeImage.redactions = [
            Redaction(rect: PixelRect(x: 70, y: 20, width: 60, height: 80), style: .solid)
        ]
        let output = try Renderer.render(document)

        #expect(output.colorSpace?.name as String? == CGColorSpace.displayP3 as String)
        #expect(output.width == 200 && output.height == 120)
        let before = PixelGrid(image), after = PixelGrid(output)
        #expect(after.pixel(5, 5) == before.pixel(5, 5), "a pixel outside the box is unchanged")
        #expect(after.pixel(190, 110) == before.pixel(190, 110))
        #expect(after.pixel(100, 60) != before.pixel(100, 60), "the box did burn in")
    }

    /// The blur works on a copy no larger than 1024 pixels, and the backdrop still fills the whole canvas.
    @Test func aBlurredWallpaperBackdropFillsALargeCanvas() throws {
        let backdrop = Backdrop(padding: 0.5, fill: .wallpaper(wallpaperID: "dune", blur: 0.7))
        let document = RenderFixture.document(width: 1500, height: 2000, backdrop: backdrop)

        let output = try Renderer.render(document)

        let expected = Renderer.outputSize(canvas: Layout.composition(for: document).size)
        #expect(PixelSize(width: output.width, height: output.height) == expected)
        let grid = PixelGrid(output)
        for (x, y) in [(0, 0), (output.width - 1, 0), (0, output.height - 1), (output.width - 1, output.height - 1)] {
            #expect(grid.pixel(x, y).a == 255, "the corner (\(x), \(y)) is covered by the backdrop")
        }
    }
}
