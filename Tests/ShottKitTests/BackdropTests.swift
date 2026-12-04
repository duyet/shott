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
