import CoreGraphics
import CoreImage
import Foundation
import Metal
import Testing
import UIKit
@testable import Shott

/// Where a whole render spends its time, printed as "perf name=value" lines that the CI perf report lists.
/// plans/033-render-perf.md holds the numbers. The ceilings are loose: they catch a render that became several times
/// slower, not the speed of the runner. It runs only in a perf run (`Trait.perfRun`); `RenderPerfTests` holds the
/// everyday budgets.
@Suite(.perfRun)
struct RenderPipelinePerfTests {
    /// The editor's preview size before the canvas reports the screen's.
    static let previewPixel = 1600

    private static func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
    }

    /// The fastest of `runs`, as in `RenderPerfTests`: other work on the runner can only slow a run down.
    private static func sample(runs: Int = 5, _ work: () throws -> Void) rethrows -> Double {
        var fastest = Double.infinity
        for _ in 0..<runs { fastest = min(fastest, milliseconds(try ContinuousClock().measure(work))) }
        return fastest
    }

    private static func text(_ value: Double) -> String { String(format: "%.1f", value) }

    private static func report(_ line: String, named name: String) {
        print(line)
        Attachment.record(Data(line.utf8), named: "\(name).txt")
    }

    private static func screenshot() -> CGImage {
        RenderFixture.image(width: 1179, height: 2556, stripes: true)
    }

    /// A preview and an export of `document` through one cache, as the editor renders: the first render fills the
    /// cache and is not timed, so the numbers are a step that leaves the screenshots and the canvas alone.
    @discardableResult
    private static func measure(
        _ name: String, _ document: ShotDocument, photos: PhotoBackdropStore = .shared, runs: Int = 5
    ) throws -> (preview: Double, export: Double) {
        let cache = RenderCache()
        _ = try Renderer.render(document, maxPixel: previewPixel, photos: photos, cache: cache)
        let preview = try sample(runs: runs) {
            _ = try Renderer.render(document, maxPixel: previewPixel, photos: photos, cache: cache)
        }
        _ = try Renderer.render(document, photos: photos, cache: cache)
        let export = try sample(runs: runs) { _ = try Renderer.render(document, photos: photos, cache: cache) }
        report(
            "perf \(name)_preview_ms=\(text(preview)) \(name)_export_ms=\(text(export))", named: "perf-\(name)")
        #expect(preview < 2000, "\(name) preview regressed: \(preview) ms")
        #expect(export < 20000, "\(name) export regressed: \(export) ms")
        return (preview, export)
    }

    /// One iPhone screenshot under each kind of backdrop. "bare" has none, so its render is the screenshot itself.
    @Test func aRenderOfOneScreenshotByBackdrop() throws {
        _ = try #require(Wallpaper.image(named: "aurora")?.cgImage, "The wallpaper cases need the bundled wallpaper")
        let gradient = Fill.gradient(presetID: "ocean", style: .linear, swapped: false, angle: 0)
        let cases: [(name: String, backdrop: Backdrop?)] = [
            ("bare", nil),
            ("gradient", Backdrop(fill: gradient)),
            ("mesh", Backdrop(fill: .gradient(presetID: "ocean", style: .mesh, swapped: false, angle: 30))),
            ("shadow_off", Backdrop(shadow: 0, fill: gradient)),
            ("shadow_full", Backdrop(shadow: 1, fill: gradient)),
            ("inset", Backdrop(inset: 0.5, fill: gradient)),
            ("wallpaper", Backdrop(fill: .wallpaper(wallpaperID: "aurora", blur: 0))),
            ("wallpaper_blur", Backdrop(fill: .wallpaper(wallpaperID: "aurora", blur: 0.6))),
        ]
        let source = SourceImage(Self.screenshot())
        for item in cases {
            try Self.measure(item.name, ShotDocument(source: source, backdrop: item.backdrop))
        }
    }

    /// A picked photo is stored at up to 2048 px, the same as a wallpaper, but decoded from the store's own file.
    @Test func aRenderOverAPickedPhoto() throws {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-pipeline-photos-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let photos = PhotoBackdropStore(directory: directory)
        let id = try photos.add(Exporter.pngData(RenderFixture.image(width: 3000, height: 2250, stripes: true)))
        let source = SourceImage(Self.screenshot())
        for (name, blur) in [("photo", 0.0), ("photo_blur", 0.6)] {
            let backdrop = Backdrop(fill: .photo(photoID: id, blur: blur))
            try Self.measure(name, ShotDocument(source: source, backdrop: backdrop), photos: photos)
        }
    }

    /// Blur and pixelate boxes: the whole burn-in alone, which the first render pays, and the render that reuses it.
    /// A moved box no longer pays it: see `RenderABPerfTests.aMovedBoxAmongFive`.
    @Test func aRenderWithBlurAndPixelateBoxes() throws {
        var document = ShotDocument(source: SourceImage(Self.screenshot()), backdrop: Backdrop())
        document.activeImage.redactions = [
            Redaction(rect: PixelRect(x: 100, y: 300, width: 600, height: 90), style: .blur),
            Redaction(rect: PixelRect(x: 100, y: 900, width: 500, height: 80), style: .pixelate),
            Redaction(rect: PixelRect(x: 60, y: 1400, width: 1000, height: 700), style: .blur),
            Redaction(rect: PixelRect(x: 60, y: 2150, width: 1000, height: 300), style: .pixelate),
            Redaction(
                rect: PixelRect(x: 100, y: 600, width: 700, height: 60), style: .blur,
                target: .text(boxes: [
                    PixelRect(x: 110, y: 610, width: 300, height: 40),
                    PixelRect(x: 430, y: 610, width: 350, height: 40),
                ])),
        ]
        let image = document.activeImage
        let burn = try Self.sample {
            _ = try Renderer.burned(image, crop: Layout.effectiveCrop(image), cache: nil)
        }
        Self.report("perf redact_burn_ms=\(Self.text(burn))", named: "perf-redact-burn")
        #expect(burn < 5000, "burning the boxes in regressed: \(burn) ms")
        try Self.measure("redacted", document)
    }

    /// Six screenshots in a grid: six full-size pictures drawn down into one canvas on every render.
    @Test func aRenderOfSixScreenshots() throws {
        let source = SourceImage(Self.screenshot())
        let images = (0..<6).map { _ in ShotImage(source: source) }
        let document = ShotDocument(images: images, backdrop: Backdrop(), arrangement: Arrangement(style: .grid))
        try Self.measure("six", document, runs: 3)
    }

    /// Opening a screenshot: decode the file, then the first preview, with nothing remembered yet.
    @Test func theFirstPreviewAfterOpen() throws {
        let png = try Exporter.pngData(Self.screenshot())
        let decode = try Self.sample { _ = try ImageLoader.decode(png) }
        let first = try Self.sample {
            let document = ShotDocument(source: SourceImage(try ImageLoader.decode(png)), backdrop: Backdrop())
            _ = try Renderer.render(document, maxPixel: Self.previewPixel, cache: RenderCache())
        }
        Self.report(
            "perf open_decode_ms=\(Self.text(decode)) first_preview_ms=\(Self.text(first))", named: "perf-open")
        #expect(first < 5000, "the first preview after open regressed: \(first) ms")
    }

    /// Copy and Share encode the export as a PNG after the render. The striped fixture compresses more easily than
    /// a real screenshot, so this is the low end.
    @Test func encodingTheExportAsPNG() throws {
        let document = ShotDocument(source: SourceImage(Self.screenshot()), backdrop: Backdrop())
        let image = try Renderer.render(document)
        let encode = try Self.sample(runs: 3) { _ = try Exporter.pngData(image) }
        let megapixels = Double(image.width * image.height) / 1e6
        Self.report(
            "perf png_encode_ms=\(Self.text(encode)) png_megapixels=\(Self.text(megapixels))", named: "perf-png")
        #expect(encode < 20000, "the PNG encode regressed: \(encode) ms")
    }

    private static func blurred(_ image: CGImage, sigma: Double, in context: CIContext) -> CGImage? {
        let input = CIImage(cgImage: image)
        let output = input.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: input.extent)
        return context.createCGImage(output, from: input.extent, format: .RGBA8, colorSpace: Raster.srgb)
    }

    /// The parts of the blur a canvas-shaped layer took before plan 027, for a 2048 px picture behind an upright
    /// canvas: Core Graphics draws the picture down into the layer, then Core Image blurs it. The same blur through a
    /// software context and through a context that has drawn nothing yet shows what the GPU and a warm context
    /// (`Raster.warmUp`) are worth. Then the blur as it is made now: the whole picture, from a smaller copy.
    @Test func thePartsOfABlurredBackdropLayer() throws {
        let picture = RenderFixture.image(width: 2048, height: 2048, stripes: true)
        func drawnLayer() throws -> CGImage {
            let layer = try Raster.makeContext(width: 512, height: 1024)
            layer.draw(picture, in: CGRect(x: -256, y: 0, width: 1024, height: 1024))
            return try Raster.finish(layer)
        }
        let draw = try Self.sample { _ = try drawnLayer() }
        let layer = try drawnLayer()
        // Blur 0.6 behind a 588 x 1200 preview: sigma is 0.0088 of the picture's short side.
        let step = BackdropRenderer.blurStep(share: 0.0088)
        let small = try BackdropRenderer.blurredPicture(of: picture, step: step)
        let whole = try Self.sample { _ = try BackdropRenderer.blurredPicture(of: picture, step: step) }
        _ = Raster.blurred(layer, sigma: 9)
        let shared = Self.sample { _ = Raster.blurred(layer, sigma: 9) }

        let device = MTLCreateSystemDefaultDevice()
        let software = CIContext(options: [.useSoftwareRenderer: true])
        let softwareFirst = Self.sample(runs: 1) { _ = Self.blurred(layer, sigma: 9, in: software) }
        let softwareWarm = Self.sample { _ = Self.blurred(layer, sigma: 9, in: software) }
        var line =
            "perf metal_device=\(device == nil ? 0 : 1) blur_layer_draw_ms=\(Self.text(draw))"
            + " blur_ci_ms=\(Self.text(shared)) blur_ci_software_first_ms=\(Self.text(softwareFirst))"
            + " blur_ci_software_ms=\(Self.text(softwareWarm)) blur_picture_ms=\(Self.text(whole))"
            + " blur_picture_side=\(small.width)"
        if let device {
            let metal = CIContext(mtlDevice: device)
            let metalFirst = Self.sample(runs: 1) { _ = Self.blurred(layer, sigma: 9, in: metal) }
            let metalWarm = Self.sample { _ = Self.blurred(layer, sigma: 9, in: metal) }
            line += " blur_ci_metal_first_ms=\(Self.text(metalFirst)) blur_ci_metal_ms=\(Self.text(metalWarm))"
        }
        Self.report(line, named: "perf-blur-parts")
        #expect(shared < 5000, "the backdrop blur regressed: \(shared) ms")
    }
}
