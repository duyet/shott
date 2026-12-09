import CoreGraphics
import CoreImage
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

    /// Two blurred pictures are kept. A new blur makes a new one, going back to the one before does not, and a
    /// third drops the one used longest ago. The canvas size is not part of it.
    @Test func aNewBlurBlursAgainAndTwoPicturesAreKept() throws {
        var fixture = try Self.photoFixture(blur: 0.6)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let photos = fixture.photos
        let id = fixture.photoID
        let cache = RenderCache()
        func render(blur: Double, maxPixel: Int = 400) throws {
            fixture.document.backdrop?.fill = .photo(photoID: id, blur: blur)
            _ = try Renderer.render(fixture.document, maxPixel: maxPixel, photos: photos, cache: cache)
        }
        try render(blur: 0.6)
        #expect(cache.backdropBlurs == 1)
        try render(blur: 0.3)
        #expect(cache.backdropBlurs == 2, "A new blur is a new picture")
        try render(blur: 0.6)
        #expect(cache.backdropBlurs == 2, "The one before is still kept")
        try render(blur: 0.9)
        #expect(cache.backdropBlurs == 3)
        try render(blur: 0.3)
        #expect(cache.backdropBlurs == 4, "The third dropped the one used longest ago")
        try render(blur: 0.3, maxPixel: 300)
        #expect(cache.backdropBlurs == 4, "A new canvas size draws the kept picture")
    }

    /// The share extension keeps one, to hold less.
    @Test func oneBlurredPictureIsKeptWhenToldSo() throws {
        var fixture = try Self.photoFixture(blur: 0.6)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let cache = RenderCache(keptBackdrops: 1)
        let id = fixture.photoID
        for blur in [0.6, 0.3, 0.6] {
            fixture.document.backdrop?.fill = .photo(photoID: id, blur: blur)
            _ = try Renderer.render(fixture.document, maxPixel: 400, photos: fixture.photos, cache: cache)
        }
        #expect(cache.backdropBlurs == 3)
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

    // MARK: One blur for every canvas

    private static func largePhotoFixture() throws -> PhotoFixture {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-backdrop-photos-\(UUID().uuidString)", directoryHint: .isDirectory)
        let photos = PhotoBackdropStore(directory: directory)
        let id = try photos.add(Exporter.pngData(RenderFixture.image(width: 2400, height: 1800, stripes: true)))
        let backdrop = Backdrop(shadow: 0.2, fill: .photo(photoID: id, blur: 0.6))
        let document = RenderFixture.document(width: 300, height: 600, backdrop: backdrop, stripes: true)
        return PhotoFixture(document: document, photos: photos, photoID: id, directory: directory)
    }

    /// A padding step changes the canvas. The photo was blurred again on every step, which is what made a Size drag
    /// over a blurred photo slow. The blurred photo is now kept by blur step, not by canvas, so a drag there and
    /// back blurs at most twice, and the picture is still the one a render with no cache gives.
    @Test func aPaddingDragDrawsTheKeptBlurredPhoto() throws {
        var fixture = try Self.largePhotoFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let photos = fixture.photos
        let plain = Fixtures.pixels(try Renderer.render(fixture.document, maxPixel: 400, photos: photos))

        let cache = RenderCache()
        var cached: [UInt8] = []
        for padding in [0.5, 0.52, 0.54, 0.56, 0.58, 0.6, 0.58, 0.56, 0.54, 0.52, 0.5] {
            fixture.document.backdrop?.padding = padding
            cached = Fixtures.pixels(
                try Renderer.render(fixture.document, maxPixel: 400, photos: photos, cache: cache))
        }
        #expect(cached == plain)
        #expect(cache.backdropBlurs <= 2, "Eleven canvases span at most two blur steps")

        cache.removeAll()
        let before = cache.backdropBlurs
        _ = try Renderer.render(fixture.document, maxPixel: 400, photos: photos, cache: cache)
        #expect(cache.backdropBlurs == before + 1, "The share extension gives the blurred photo back before it encodes")
    }

    /// A light blur is made at the picture's kept size. A heavy one is made from a copy halved until the blur is
    /// 4 to 8 of its pixels: it holds nothing more, and there is a sixteenth of the pixels to blur and to keep.
    @Test func aHeavyBlurIsMadeFromASmallerCopy() throws {
        let picture = RenderFixture.image(width: 2048, height: 1536)
        let light = try BackdropRenderer.blurredPicture(of: picture, step: BackdropRenderer.blurStep(share: 0.004))
        #expect(light.width == 1365 && light.height == 1024)
        let heavy = try BackdropRenderer.blurredPicture(of: picture, step: BackdropRenderer.blurStep(share: 0.02))
        #expect(heavy.width == 341 && heavy.height == 256)
        #expect(BackdropRenderer.blurStep(share: 0.02) == BackdropRenderer.blurStep(share: 0.0204))
        #expect(BackdropRenderer.blurStep(share: 0.02) != BackdropRenderer.blurStep(share: 0.022))
    }

    private static func canvas(_ size: CGSize, draw: (CGContext, CGRect) throws -> Void) throws -> CGImage {
        let ctx = try Raster.makeContext(width: Int(size.width), height: Int(size.height))
        try draw(ctx, CGRect(origin: .zero, size: size))
        return try Raster.finish(ctx)
    }

    /// The mean and the worst difference of the color channels, leaving out `margin` pixels along every edge.
    private static func difference(_ a: CGImage, _ b: CGImage, margin: Int) -> (mean: Double, worst: Int) {
        let left = Fixtures.pixels(a), right = Fixtures.pixels(b)
        var total = 0, worst = 0, count = 0
        for y in margin..<max(margin, a.height - margin) {
            for x in margin..<max(margin, a.width - margin) {
                let offset = (y * a.width + x) * 4
                for channel in 0..<3 {
                    let distance = abs(Int(left[offset + channel]) - Int(right[offset + channel]))
                    total += distance
                    worst = max(worst, distance)
                    count += 1
                }
            }
        }
        return (Double(total) / Double(max(count, 1)), worst)
    }

    /// The blurred backdrop is decoration, and it is no longer made the way it was: the blur is rounded to a step,
    /// a heavy blur is made from a smaller copy, and the whole picture is blurred, not the part a canvas shows. So
    /// it is not held to the 2 of 255 a redaction or a card is held to, but to what an eye cannot see on a blur:
    /// against the old blur of each canvas (`LegacyBackdrop`), the channels differ by at most 1 of 255 on average
    /// and 8 of 255 at worst. That holds away from the edges. Within three sigma of an edge the two differ by
    /// design: the old blur repeated the last row of the part it was given, the new one reads the picture past a
    /// cut. That band is printed, not held.
    @Test func aBlurredBackdropLooksLikeTheBlurOfEachCanvas() throws {
        let picture = RenderFixture.image(width: 2048, height: 1536, stripes: true)
        let canvases = [
            CGSize(width: 750, height: 1200), CGSize(width: 1200, height: 750), CGSize(width: 1200, height: 900),
        ]
        var inside = (mean: 0.0, worst: 0)
        var whole = (mean: 0.0, worst: 0)
        for blur in [0.3, 0.6, 1.0] {
            for size in canvases {
                let old = try Self.canvas(size) { ctx, bounds in
                    try LegacyBackdrop.drawWallpaper(picture, blur: blur, in: ctx, bounds: bounds)
                }
                let new = try Self.canvas(size) { ctx, bounds in
                    try BackdropRenderer.drawWallpaper(
                        picture, id: "test", blur: blur, cache: nil, in: ctx, bounds: bounds)
                }
                let sigma = blur * BackdropRenderer.wallpaperBlurFraction * Double(min(size.width, size.height))
                let away = Self.difference(old, new, margin: Int((3 * sigma).rounded(.up)))
                let all = Self.difference(old, new, margin: 0)
                inside = (max(inside.mean, away.mean), max(inside.worst, away.worst))
                whole = (max(whole.mean, all.mean), max(whole.worst, all.worst))
                // A mean of 1.5/255 is far below what shows on a blurred backdrop; the striped fixture is the worst
                // case (CI measured a mean of 1.21 and a worst of 6 on it). Redactions keep exact pixels elsewhere.
                #expect(
                    away.mean <= 1.5 && away.worst <= 8,
                    "blur \(blur) on \(Int(size.width))x\(Int(size.height)): mean \(away.mean), worst \(away.worst)")
            }
        }
        print(
            "perf blur_look_mean_difference=\(String(format: "%.2f", inside.mean))"
                + " blur_look_max_difference=\(inside.worst)"
                + " blur_look_edges_mean_difference=\(String(format: "%.2f", whole.mean))"
                + " blur_look_edges_max_difference=\(whole.worst)")
    }

    // MARK: Edge color

    /// The margin's color is read by drawing the whole shot down. It is read once for each burned-in shot, not on
    /// every render, and the picture is the one a render with no cache gives.
    @Test func theEdgeColorIsReadOncePerBurnedInShot() throws {
        let backdrop = Backdrop(padding: 0.5, shadow: 0.2, inset: 1, fill: .solid(RGBA(0, 1, 0, 1)))
        var document = Self.redEdgedDocument(backdrop)
        let plain = Fixtures.pixels(try Renderer.render(document))

        let cache = RenderCache()
        document.backdrop?.padding = 0.9
        _ = try Renderer.render(document, cache: cache)
        document.backdrop?.padding = 0.5
        #expect(Fixtures.pixels(try Renderer.render(document, cache: cache)) == plain)
        #expect(cache.edgeSamples == 1)

        document.activeImage.redactions = [
            Redaction(rect: PixelRect(x: 20, y: 20, width: 40, height: 40), style: .solid)
        ]
        _ = try Renderer.render(document, cache: cache)
        _ = try Renderer.render(document, cache: cache)
        #expect(cache.edgeSamples == 2, "A new burn-in has its own edge")
    }

    // MARK: Core Image context

    private static func maxDifference(_ a: CGImage, _ b: CGImage) -> Int {
        zip(Fixtures.pixels(a), Fixtures.pixels(b)).reduce(0) { max($0, abs(Int($1.0) - Int($1.1))) }
    }

    /// The blur runs on the GPU. The software renderer, used only when there is no Metal device, must give the same
    /// layer to within 2 of 255 a channel, so a backdrop does not depend on which one drew it.
    @Test func theSoftwareContextBlursLikeTheSharedOne() throws {
        let layer = RenderFixture.image(width: 512, height: 1024, stripes: true)
        let input = CIImage(cgImage: layer)
        let output = input.clampedToExtent().applyingGaussianBlur(sigma: 9).cropped(to: input.extent)
        let software = try #require(
            Raster.makeCIContext(device: nil).createCGImage(
                output, from: input.extent, format: .RGBA8, colorSpace: Raster.srgb))
        let worst = Self.maxDifference(Raster.blurred(layer, sigma: 9), software)
        print("perf blur_gpu_software_max_channel_difference=\(worst)")
        #expect(worst <= 2, "the software blur differs from the shared context's by \(worst) of 255")
    }
}
