import Foundation
import Testing
@testable import Shott

struct RenderPerfTests {
    private static func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
    }

    /// The fastest of 10 runs. Other suites run in parallel on a shared CI runner and can only slow a run down, so
    /// the fastest run is the work's own cost; the median of the same runs swung from 361 to 1687 ms between CI runs
    /// on the padding step. A real regression slows every run, so it still shows here.
    private static func sample(_ work: () throws -> Void) rethrows -> Double {
        var fastest = Double.infinity
        for _ in 0..<10 { fastest = min(fastest, milliseconds(try ContinuousClock().measure(work))) }
        return fastest
    }

    @Test func previewAndExportStayFastOnAnIPhoneScreenshot() throws {
        let backdrop = Backdrop(fill: .gradient(presetID: "ocean", style: .mesh, swapped: false, angle: 30))
        let document = RenderFixture.document(width: 1179, height: 2556, backdrop: backdrop, stripes: true)
        _ = try Renderer.render(document, maxPixel: 1200)
        _ = try Renderer.render(document)

        let preview = try Self.sample { _ = try Renderer.render(document, maxPixel: 1200) }
        let export = try Self.sample { _ = try Renderer.render(document) }
        let line = "perf preview_ms=\(String(format: "%.1f", preview)) export_ms=\(String(format: "%.1f", export))"
        print(line)
        Attachment.record(Data(line.utf8), named: "perf.txt")

        #expect(preview < 500, "preview render regressed: \(preview) ms")
        #expect(export < 5000, "export render regressed: \(export) ms")
    }

    private static func redactedDocument(width: Int = 1179, height: Int = 2556) -> ShotDocument {
        var document = RenderFixture.document(width: width, height: height, backdrop: Backdrop(), stripes: true)
        document.activeImage.redactions = [
            Redaction(rect: PixelRect(x: 100, y: 300, width: 600, height: 90), style: .blur),
            Redaction(rect: PixelRect(x: 100, y: 900, width: 500, height: 80), style: .pixelate),
        ]
        return document
    }

    /// Auto-hide leaves boxes on most screenshots, and then every backdrop tweak, preview size and the Copy that
    /// follows used to redact the full-size pixels again. The budget is one burn-in until a box or the crop changes.
    @Test func backdropAndPreviewSizeChangesReuseTheBurnedInShot() throws {
        var document = Self.redactedDocument()
        let cache = RenderCache()
        for padding in [0.1, 0.3, 0.5, 0.7] {
            document.backdrop?.padding = padding
            _ = try Renderer.render(document, maxPixel: 1200, cache: cache)
        }
        _ = try Renderer.render(document, cache: cache)
        #expect(cache.burns == 1, "Only the first render burns the redactions in")

        document.activeImage.redactions[0].rect.x += 10
        _ = try Renderer.render(document, maxPixel: 1200, cache: cache)
        #expect(cache.burns == 2, "A moved box is burned in again")
        #expect(cache.partBurns == 1, "From the kept shot, so only that box")
        document.activeImage.crop = PixelRect(x: 0, y: 0, width: 1000, height: 2000)
        _ = try Renderer.render(document, maxPixel: 1200, cache: cache)
        #expect(cache.burns == 3, "So is a new crop")
    }

    /// The cache must never change the picture, or preview and export would drift.
    @Test func aCachedRenderIsTheSamePicture() throws {
        let document = Self.redactedDocument(width: 300, height: 600)
        let cache = RenderCache()
        let plain = Fixtures.pixels(try Renderer.render(document, maxPixel: 400))
        _ = try Renderer.render(document, maxPixel: 200, cache: cache)
        #expect(Fixtures.pixels(try Renderer.render(document, maxPixel: 400, cache: cache)) == plain)
        #expect(cache.burns == 1)
    }

    /// A shot over the pixel limit is never held between renders, so a huge image cannot sit in memory twice.
    @Test func aShotOverTheLimitIsNotKeptInTheCache() throws {
        var document = Self.redactedDocument(width: 300, height: 600)
        document.activeImage.quarters = 1
        document.activeImage.crop = PixelRect(Orientation.size(document.activeImage.source.pixelSize, quarters: 1))
        let cache = RenderCache(maxPixels: 100_000)
        _ = try Renderer.render(document, maxPixel: 600, cache: cache)
        _ = try Renderer.render(document, maxPixel: 600, cache: cache)
        #expect(cache.burns == 2)
        #expect(cache.turns == 2)
    }

    /// A long scrolling capture is well over 8 MP. It used to be burned in again on every backdrop change.
    @Test func aLongCaptureIsKeptLikeAnyOtherShot() throws {
        var document = Self.redactedDocument(width: 1179, height: 9000)
        let cache = RenderCache()
        _ = try Renderer.render(document, maxPixel: 600, cache: cache)
        document.backdrop?.padding = 0.2
        _ = try Renderer.render(document, maxPixel: 600, cache: cache)
        #expect(cache.burns == 1)
    }

    /// The scan, every drawn box and every hold on a turned picture ask for the turned source. It is turned once.
    @Test func theTurnedSourceIsMadeOncePerSourceAndTurn() throws {
        var document = RenderFixture.document(width: 40, height: 20)
        let cache = RenderCache()
        #expect(cache.orientedImage(of: document.activeImage) === document.activeImage.source.cgImage)
        #expect(cache.turns == 0, "No turn, nothing to make")

        document.activeImage.quarters = 1
        let first = try #require(cache.orientedImage(of: document.activeImage))
        let second = try #require(cache.orientedImage(of: document.activeImage))
        #expect(first === second)
        #expect(first.width == 20 && first.height == 40)
        #expect(cache.turns == 1)

        document.activeImage.quarters = 5
        #expect(cache.orientedImage(of: document.activeImage) === first, "Five quarter turns are one")
        document.activeImage.quarters = 2
        let half = try #require(cache.orientedImage(of: document.activeImage))
        #expect(half.width == 40 && cache.turns == 2)
    }

    @Test func renderingATurnedShotThroughTheCacheTurnsItOnce() throws {
        var document = Self.redactedDocument(width: 300, height: 600)
        document.activeImage.quarters = 1
        document.activeImage.crop = PixelRect(Orientation.size(document.activeImage.source.pixelSize, quarters: 1))
        let cache = RenderCache()
        for padding in [0.1, 0.3] {
            document.backdrop?.padding = padding
            _ = try Renderer.render(document, maxPixel: 400, cache: cache)
        }
        document.activeImage.redactions[0].rect.x += 10
        _ = try Renderer.render(document, maxPixel: 400, cache: cache)
        #expect(cache.turns == 1)
        #expect(cache.burns == 2)
    }

    /// Past 1.5x zoom the preview is the full export, and a finger moves a box there: each step burns the box in and
    /// composes the whole canvas with its backdrop and shadow. The ceiling is the export's, so a step that costs
    /// more than a whole export is caught, not runner speed.
    @Test func movingABoxAtFullResolutionStaysInTheExportBudget() throws {
        var document = Self.redactedDocument()
        document.backdrop = Backdrop(fill: .gradient(presetID: "ocean", style: .mesh, swapped: false, angle: 30))
        let cache = RenderCache()
        _ = try Renderer.render(document, cache: cache)
        var step = 1
        let moved = try Self.sample {
            step = -step
            document.activeImage.redactions[0].rect.x += 8 * step
            _ = try Renderer.render(document, cache: cache)
        }
        let line = "perf zoomed_box_move_ms=\(Int(moved.rounded()))"
        print(line)
        Attachment.record(Data(line.utf8), named: "perf-zoomed-move.txt")
        #expect(moved < 5000, "a box move at full resolution regressed: \(moved) ms")
    }

    private static func blurredPhotoDocument(
        in directory: URL
    ) throws -> (document: ShotDocument, photos: PhotoBackdropStore) {
        let photos = PhotoBackdropStore(directory: directory)
        let id = try photos.add(Exporter.pngData(RenderFixture.image(width: 3000, height: 3000, stripes: true)))
        #expect(photos.image(id: id)?.width == PhotoBackdropStore.maxPixel)

        var document = Self.redactedDocument()
        document.backdrop = Backdrop(fill: .photo(photoID: id, blur: 0.6))
        return (document, photos)
    }

    private static func temporaryPhotoDirectory() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "shott-perf-photos-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    /// A wallpaper or photo is up to 2048 x 2048. A shadow, corner or offset step leaves the picture, the blur and
    /// the canvas alone, so the blurred layer is made once and each step only draws it up and composes. The budget
    /// is the preview's, the same as a gradient step: before the blur was kept this step cost 1.1 s on CI.
    @Test func aShadowStepOverABlurredPhotoStaysInThePreviewBudget() throws {
        let directory = Self.temporaryPhotoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixture = try Self.blurredPhotoDocument(in: directory)
        var document = fixture.document
        let photos = fixture.photos
        let cache = RenderCache()
        _ = try Renderer.render(document, maxPixel: 1200, photos: photos, cache: cache)
        var shadow = 0.2
        let step = try Self.sample {
            shadow = shadow == 0.2 ? 0.6 : 0.2
            document.backdrop?.shadow = shadow
            _ = try Renderer.render(document, maxPixel: 1200, photos: photos, cache: cache)
        }
        let line = "perf photo_shadow_step_ms=\(Int(step.rounded()))"
        print(line)
        Attachment.record(Data(line.utf8), named: "perf-photo-shadow.txt")
        #expect(cache.backdropBlurs == 1, "Only the first render blurs the photo")
        #expect(step < 500, "a shadow step over a blurred photo regressed: \(step) ms")
    }

    /// A padding step changes the canvas. The blurred photo is kept by blur step, not by canvas, so the two canvases
    /// here blur once each and every later step only draws. The budget is the one this test had before that.
    @Test func aPaddingStepOverABlurredPhotoStaysInThePreviewBudget() throws {
        let directory = Self.temporaryPhotoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixture = try Self.blurredPhotoDocument(in: directory)
        var document = fixture.document
        let photos = fixture.photos
        let cache = RenderCache()
        _ = try Renderer.render(document, maxPixel: 1200, photos: photos, cache: cache)
        var padding = 0.2
        let step = try Self.sample {
            padding = padding == 0.2 ? 0.6 : 0.2
            document.backdrop?.padding = padding
            _ = try Renderer.render(document, maxPixel: 1200, photos: photos, cache: cache)
        }
        let line = "perf photo_backdrop_step_ms=\(Int(step.rounded()))"
        print(line)
        Attachment.record(Data(line.utf8), named: "perf-photo-backdrop.txt")
        #expect(cache.backdropBlurs <= 3, "Three canvases are at most three blur steps, however many are drawn")
        #expect(step < 1500, "a slider step over a blurred photo regressed: \(step) ms")
    }

    @Test func aBackdropDragOverRedactionsStaysInThePreviewBudget() throws {
        var document = Self.redactedDocument()
        let cache = RenderCache()
        _ = try Renderer.render(document, maxPixel: 1200, cache: cache)
        var padding = 0.2
        let cached = try Self.sample {
            padding = padding == 0.2 ? 0.6 : 0.2
            document.backdrop?.padding = padding
            _ = try Renderer.render(document, maxPixel: 1200, cache: cache)
        }
        let uncached = try Self.sample { _ = try Renderer.render(document, maxPixel: 1200) }
        let line = "perf cached_preview_ms=\(Int(cached.rounded())) uncached_preview_ms=\(Int(uncached.rounded()))"
        print(line)
        Attachment.record(Data(line.utf8), named: "perf-cache.txt")
        #expect(cache.burns == 1)
        #expect(cached < 500, "a backdrop drag over redactions regressed: \(cached) ms")
    }
}
