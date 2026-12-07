import CoreGraphics
import Foundation
import Testing
@testable import Shott

struct BackdropTests {
    @Test func backdropSurvivesACodableRoundTrip() throws {
        let fills: [Fill] = [
            .solid(RGBA(0.1, 0.2, 0.3, 0.4)),
            .gradient(presetID: "dusk", style: .mesh, swapped: true, angle: 135),
            .wallpaper(wallpaperID: "dune", blur: 0.7),
            .photo(photoID: "0F8F5E0B-5A55-4A2A-9D43-2C0D5F2B7E11", blur: 0.4),
        ]
        for fill in fills {
            let backdrop = Backdrop(
                padding: 0.4, shadow: 0.6, inset: 0.2, outerRadius: 0.3, innerRadius: 0.8,
                aspect: .story9x16, offsetX: -0.5, offsetY: 0.25, fill: fill)
            let data = try JSONEncoder().encode(backdrop)
            #expect(try JSONDecoder().decode(Backdrop.self, from: data) == backdrop)
        }
    }

    @Test func presetCatalogMatchesTheContract() {
        #expect(BackdropPresets.gradients.count == 18)
        #expect(BackdropPresets.gradients.first?.id == "ocean")
        #expect(Set(BackdropPresets.gradients.map(\.id)).count == 18)
        #expect(BackdropPresets.gradients.allSatisfy { (2...4).contains($0.colors.count) })
        #expect(BackdropPresets.solids.count == 8)
        #expect(
            BackdropPresets.wallpaperIDs == [
                "meadow", "sorbet", "launch", "holo", "dune", "lagoon", "bloom", "pixel-sky", "mist", "mint", "canyon",
                "aurora",
            ])
    }

    @Test(arguments: BackdropPresets.gradients, GradientStyle.allCases)
    func everyPresetRendersWithoutBlackFrames(preset: GradientPreset, style: GradientStyle) throws {
        let backdrop = Backdrop(
            padding: 1, shadow: 0.5, fill: .gradient(presetID: preset.id, style: style, swapped: false, angle: 45))
        let document = RenderFixture.document(width: 200, height: 300, backdrop: backdrop, stripes: true)
        let image = try Renderer.render(document, maxPixel: 400)
        let grid = PixelGrid(image)

        for (x, y) in [(3, 3), (grid.width - 4, 3), (3, grid.height - 4), (grid.width - 4, grid.height - 4)] {
            let p = grid.pixel(x, y)
            #expect(p.a == 255)
            #expect(max(p.r, p.g, p.b) > 12)
        }
        Attachment.record(try Exporter.pngData(image), named: "\(preset.id)-\(style.rawValue).png")
    }

    // MARK: Inset

    /// A blue screenshot with a solid red band along every edge, wider than one sample of the edge color.
    private static func redEdged(width: Int, height: Int) -> CGImage {
        let ctx = try! Raster.makeContext(width: width, height: height)
        ctx.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 12, y: 12, width: width - 24, height: height - 24))
        return try! Raster.finish(ctx)
    }

    private static func redEdgedDocument(_ backdrop: Backdrop) -> ShotDocument {
        ShotDocument(source: SourceImage(redEdged(width: 100, height: 200)), backdrop: backdrop)
    }

    /// The margin takes the screenshot's edge color, so the card reads as one piece with the screenshot, and the
    /// backdrop only shows outside the card.
    @Test func theInsetMarginIsTheEdgeColorAndTheBackdropShowsOutsideTheCard() throws {
        let backdrop = Backdrop(
            padding: 1, shadow: 0, inset: 1, innerRadius: 0, fill: .solid(RGBA(0, 1, 0, 1)))
        let document = Self.redEdgedDocument(backdrop)
        let layout = RenderFixture.canvas(document)
        let grid = PixelGrid(try Renderer.render(document))
        #expect(grid.width == layout.size.width && grid.height == layout.size.height)

        let card = layout.cardRect, image = layout.imageRect
        #expect(image.minX - card.minX >= 8, "A full inset slider leaves a real margin")
        let inMargin = grid.pixel(Int(card.minX) + 3, Int(card.midY))
        #expect(inMargin.r > 200 && inMargin.g < 60 && inMargin.b < 60)
        let outside = grid.pixel(Int(card.minX) - 5, Int(card.midY))
        #expect(outside.g == 255 && outside.r == 0 && outside.b == 0)
        let inside = grid.pixel(Int(image.midX), Int(image.midY))
        #expect(inside.b > 200 && inside.r < 40, "The screenshot is drawn whole inside the margin")
    }

    @Test func theEdgeColorIsTheMedianOfTheBorderRing() throws {
        let color = try BackdropRenderer.edgeColor(of: Self.redEdged(width: 100, height: 200))
        let parts = color.components ?? []
        #expect(parts.count == 4)
        #expect(parts[0] > 0.9 && parts[1] < 0.1 && parts[2] < 0.1)
        #expect(color.alpha == 1)
    }

    /// With no inset the card is the screenshot, so nothing is drawn around it. A slider value that rounds to 0 px
    /// must render byte for byte like 0.
    @Test func noInsetRendersLikeABackdropWithoutTheFeature() throws {
        func render(inset: Double) throws -> [UInt8] {
            let backdrop = Backdrop(
                padding: 0.5, shadow: 0.5, inset: inset, innerRadius: 0.5, fill: .solid(RGBA(0, 1, 0, 1)))
            return Fixtures.pixels(try Renderer.render(Self.redEdgedDocument(backdrop)))
        }
        let none = try render(inset: 0)
        #expect(try render(inset: 0.01) == none, "0.01 of a 100 px short side rounds to no margin")
        let layout = RenderFixture.canvas(Self.redEdgedDocument(Backdrop(padding: 0.5)))
        #expect(layout.cardRect == layout.imageRect)
        #expect(layout.size == PixelSize(width: 130, height: 230))
        #expect(try render(inset: 1) != none)
    }

    @Test func theScreenshotCornersStayRoundedInsideTheCardWhenTheInsetIsLarge() throws {
        let backdrop = Backdrop(
            padding: 0.5, shadow: 0, inset: 1, innerRadius: 1, fill: .solid(RGBA(0, 1, 0, 1)))
        let document = Self.redEdgedDocument(backdrop)
        let layout = RenderFixture.canvas(document)
        let grid = PixelGrid(try Renderer.render(document))
        // The card radius is a quarter of its short side; inside, the floor keeps half of it.
        let image = layout.imageRect
        let corner = grid.pixel(Int(image.minX), Int(image.minY))
        #expect(corner.r > 200 && corner.b < 60, "The clipped corner shows the red margin, not the blue screenshot")
        let inside = grid.pixel(Int(image.midX), Int(image.midY))
        #expect(inside.b > 200)
    }

    // MARK: Blurred photo backdrop cache

    private struct PhotoFixture {
        var document: ShotDocument
        let photos: PhotoBackdropStore
        let photoID: String
        let directory: URL
    }

    private static func photoFixture(blur: Double) throws -> PhotoFixture {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-backdrop-photos-\(UUID().uuidString)", directoryHint: .isDirectory)
        let photos = PhotoBackdropStore(directory: directory)
        let id = try photos.add(Exporter.pngData(RenderFixture.image(width: 400, height: 300, stripes: true)))
        let backdrop = Backdrop(shadow: 0.2, fill: .photo(photoID: id, blur: blur))
        let document = RenderFixture.document(width: 300, height: 600, backdrop: backdrop, stripes: true)
        return PhotoFixture(document: document, photos: photos, photoID: id, directory: directory)
    }

    /// A shadow step leaves the picture, the blur and the canvas alone, so the blurred layer is made once. What the
    /// cache hands back is the layer a miss would make, so the picture is the same one.
    @Test func aCachedPhotoBlurIsTheSamePictureAndIsMadeOnce() throws {
        var fixture = try Self.photoFixture(blur: 0.6)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let photos = fixture.photos
        let plain = Fixtures.pixels(try Renderer.render(fixture.document, maxPixel: 400, photos: photos))

        let cache = RenderCache()
        fixture.document.backdrop?.shadow = 0.7
        _ = try Renderer.render(fixture.document, maxPixel: 400, photos: photos, cache: cache)
        fixture.document.backdrop?.shadow = 0.2
        let cached = Fixtures.pixels(
            try Renderer.render(fixture.document, maxPixel: 400, photos: photos, cache: cache))
        #expect(cached == plain)
        #expect(cache.backdropBlurs == 1)
    }

    /// One layer is kept. A new blur or canvas makes a new one, and going back makes the first again.
    @Test func aNewBlurOrCanvasBlursAgainAndOnlyOneLayerIsKept() throws {
        var fixture = try Self.photoFixture(blur: 0.6)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let photos = fixture.photos
        let id = fixture.photoID
        let cache = RenderCache()
        _ = try Renderer.render(fixture.document, maxPixel: 400, photos: photos, cache: cache)
        #expect(cache.backdropBlurs == 1)

        fixture.document.backdrop?.fill = .photo(photoID: id, blur: 0.3)
        _ = try Renderer.render(fixture.document, maxPixel: 400, photos: photos, cache: cache)
        #expect(cache.backdropBlurs == 2, "A new blur is a new layer")

        fixture.document.backdrop?.fill = .photo(photoID: id, blur: 0.6)
        _ = try Renderer.render(fixture.document, maxPixel: 400, photos: photos, cache: cache)
        #expect(cache.backdropBlurs == 3, "The first layer was dropped for the second")

        _ = try Renderer.render(fixture.document, maxPixel: 300, photos: photos, cache: cache)
        #expect(cache.backdropBlurs == 4, "A new canvas size is a new layer")
    }

    @Test func aBlurLayerOverThePixelCapIsNotKept() throws {
        let fixture = try Self.photoFixture(blur: 0.6)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let cache = RenderCache(maxBackdropPixels: 100)
        _ = try Renderer.render(fixture.document, maxPixel: 400, photos: fixture.photos, cache: cache)
        _ = try Renderer.render(fixture.document, maxPixel: 400, photos: fixture.photos, cache: cache)
        #expect(cache.backdropBlurs == 2)
    }

    @Test func aMissingPhotoOrNoBlurMakesNoBlurLayer() throws {
        var fixture = try Self.photoFixture(blur: 0)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let cache = RenderCache()
        _ = try Renderer.render(fixture.document, maxPixel: 400, photos: fixture.photos, cache: cache)
        fixture.document.backdrop?.fill = .photo(photoID: "missing", blur: 0.6)
        _ = try Renderer.render(fixture.document, maxPixel: 400, photos: fixture.photos, cache: cache)
        #expect(cache.backdropBlurs == 0)
    }
}
