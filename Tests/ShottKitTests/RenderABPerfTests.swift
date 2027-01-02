import CoreGraphics
import CoreImage
import Foundation
import Testing
@testable import Shott

/// The old way against the new way, in one process. Two CI runs cannot be compared: code nobody touched moved by 65%
/// between two runs of the simulator. So each test here runs both ways in turn, old then new, round after round,
/// after one untimed round of each, and prints the median of each as "perf name_old_ms=… name_new_ms=…". Whatever
/// the runner is doing, it does to both. The old way lives in the test target (`LegacyBackdrop`) or is the whole
/// work the app still does when it has nothing kept. A win that comes from not doing the work at all is held to
/// 0.8 of the old time. plans/033-render-perf.md holds the numbers. It takes minutes, so it runs only in a perf run
/// (`Trait.perfRun`); `IncrementalBurnTests` and `BackdropTests` hold the exactness in every run.
@Suite(.serialized, .perfRun)
struct RenderABPerfTests {
    private static func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
    }

    @discardableResult
    private static func compare(
        _ name: String, rounds: Int = 9, old: () throws -> Void, new: () throws -> Void
    ) rethrows -> (old: Double, new: Double) {
        try old()
        try new()
        var olds: [Double] = [], news: [Double] = []
        for _ in 0..<rounds {
            olds.append(milliseconds(try ContinuousClock().measure(old)))
            news.append(milliseconds(try ContinuousClock().measure(new)))
        }
        return report(name, olds: olds, news: news)
    }

    private static func report(_ name: String, olds: [Double], news: [Double]) -> (old: Double, new: Double) {
        let result = (old: Layout.median(olds), new: Layout.median(news))
        let line =
            "perf \(name)_old_ms=\(String(format: "%.2f", result.old))"
            + " \(name)_new_ms=\(String(format: "%.2f", result.new))"
        print(line)
        Attachment.record(Data(line.utf8), named: "perf-ab-\(name).txt")
        return result
    }

    private static func draw(_ size: CGSize, _ body: (CGContext, CGRect) throws -> Void) throws {
        let ctx = try Raster.makeContext(width: Int(size.width), height: Int(size.height))
        try body(ctx, CGRect(origin: .zero, size: size))
        _ = try Raster.finish(ctx)
    }

    /// A Size drag over a blurred 2048 px photo, at the two preview canvases an iPhone screenshot has at padding 0.2
    /// and 0.6. The old way blurred a layer for each canvas. The new way blurred the photo once for each blur step
    /// and now only draws it, so this is the win the plan is about.
    @Test func aPaddingStepOverABlurredPhoto() throws {
        let picture = RenderFixture.image(width: 2048, height: 2048, stripes: true)
        let canvases = [CGSize(width: 588, height: 1200), CGSize(width: 646, height: 1200)]
        let cache = RenderCache()
        var oldTurn = 0, newTurn = 0
        let step = try Self.compare("backdrop_step") {
            oldTurn += 1
            try Self.draw(canvases[oldTurn % 2]) { ctx, bounds in
                try LegacyBackdrop.drawWallpaper(picture, blur: 0.6, in: ctx, bounds: bounds)
            }
        } new: {
            newTurn += 1
            try Self.draw(canvases[newTurn % 2]) { ctx, bounds in
                try BackdropRenderer.drawWallpaper(
                    picture, id: "ab", blur: 0.6, cache: cache, in: ctx, bounds: bounds)
            }
        }
        #expect(cache.backdropBlurs <= 2, "The two canvases are at most two blur steps")
        #expect(step.new < step.old * 0.8, "a padding step draws the kept blur: \(step.new) ms against \(step.old) ms")
    }

    @Test func theFirstBlurOfAPhoto() throws {
        let picture = RenderFixture.image(width: 2048, height: 2048, stripes: true)
        let canvas = CGSize(width: 588, height: 1200)
        try Self.compare("backdrop_blur", rounds: 5) {
            try Self.draw(canvas) { ctx, bounds in
                try LegacyBackdrop.drawWallpaper(picture, blur: 0.6, in: ctx, bounds: bounds)
            }
        } new: {
            try Self.draw(canvas) { ctx, bounds in
                try BackdropRenderer.drawWallpaper(picture, id: "ab", blur: 0.6, cache: nil, in: ctx, bounds: bounds)
            }
        }
    }

    @Test func aMovedBoxAmongFive() throws {
        let image = RenderFixture.image(width: 1179, height: 2556, stripes: true)
        var boxes = [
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
        var wholeBoxes = boxes
        var kept = Redactor.Burn(image: try Redactor.apply(boxes, to: image), redactions: boxes)
        var wholeWay = 1, partWay = 1
        let move = try Self.compare("redact_move") {
            wholeWay = -wholeWay
            wholeBoxes[0].rect.x += 8 * wholeWay
            _ = try Redactor.apply(wholeBoxes, to: image)
        } new: {
            partWay = -partWay
            boxes[0].rect.x += 8 * partWay
            kept = Redactor.Burn(image: try Redactor.apply(boxes, to: image, from: kept), redactions: boxes)
        }
        let whole = Fixtures.pixels(try Redactor.apply(boxes, to: image))
        #expect(Fixtures.pixels(kept.image) == whole, "The shot burned in part is the whole burn")
        #expect(move.new < move.old * 0.8, "a moved box burns in part: \(move.new) ms against \(move.old) ms")
    }

    @Test func aMovedBoxThroughTheCache() throws {
        var document = RenderFixture.document(width: 1179, height: 2556, backdrop: Backdrop(), stripes: true)
        document.activeImage.redactions = [
            Redaction(rect: PixelRect(x: 100, y: 300, width: 600, height: 90), style: .blur),
            Redaction(rect: PixelRect(x: 100, y: 900, width: 500, height: 80), style: .pixelate),
        ]
        var plain = document
        let cache = RenderCache()
        var plainWay = 1, cachedWay = 1
        let move = try Self.compare("zoomed_box_burn") {
            plainWay = -plainWay
            plain.activeImage.redactions[0].rect.x += 8 * plainWay
            let image = plain.activeImage
            _ = try Renderer.burned(image, crop: Layout.effectiveCrop(image), cache: nil)
        } new: {
            cachedWay = -cachedWay
            document.activeImage.redactions[0].rect.x += 8 * cachedWay
            let image = document.activeImage
            _ = try Renderer.burned(image, crop: Layout.effectiveCrop(image), cache: cache)
        }
        #expect(cache.partBurns >= 9, "Every move after the first starts from the kept shot")
        #expect(move.new < move.old * 1.2, "a move through the cache regressed: \(move.new) ms against \(move.old) ms")
    }

    /// The edge color of a shot under an inset. The old way drew the full-size shot down to 32 px on every render.
    /// The cache keeps the color with the shot.
    @Test func theEdgeColorOfAKeptShot() throws {
        let image = RenderFixture.document(width: 1179, height: 2556, stripes: true).activeImage
        let cache = RenderCache()
        let shot = try Renderer.burned(image, crop: Layout.effectiveCrop(image), cache: cache)
        let edge = try Self.compare("edge_color") {
            _ = try BackdropRenderer.edgeColor(of: shot)
        } new: {
            _ = try cache.edgeColor(of: shot) { try BackdropRenderer.edgeColor(of: shot) }
        }
        #expect(cache.edgeSamples == 1)
        #expect(edge.new < edge.old * 0.8, "a kept edge color is not read again: \(edge.new) ms against \(edge.old) ms")
    }

    /// The context every blur goes through. Old: `CIContext()`, as the app had it. New: `Raster.ciContext`, on the
    /// Metal device by name and keeping no intermediates. Printed, not held: both run on the GPU, and the plan keeps
    /// the new one only while this shows it no slower.
    @Test func theBlurContext() throws {
        let layer = RenderFixture.image(width: 512, height: 1024, stripes: true)
        let input = CIImage(cgImage: layer)
        let output = input.clampedToExtent().applyingGaussianBlur(sigma: 9).cropped(to: input.extent)
        let plain = CIContext()
        Self.compare("blur_context") {
            _ = plain.createCGImage(output, from: input.extent, format: .RGBA8, colorSpace: Raster.srgb)
        } new: {
            _ = Raster.ciContext.createCGImage(output, from: input.extent, format: .RGBA8, colorSpace: Raster.srgb)
        }
    }

    /// The first Copy of an edit, from the tap to the PNG the clipboard takes. The old way saved the edit to Recent
    /// first: a second full-size PNG, of the screenshot, and a thumbnail. The new way leaves that running beside the
    /// export. Each round opens the edit anew, since only the first save writes the screenshot.
    @MainActor @Test func theFirstCopyOfAnEdit() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-copy-ab-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let defaults = try #require(UserDefaults(suiteName: "RenderABPerfTests.\(UUID().uuidString)"))
        let source = SourceImage(RenderFixture.image(width: 1290, height: 2796, stripes: true))
        func opened() async -> EditorModel {
            let model = EditorModel(source: source, defaults: defaults, recents: recents)
            model.apply { $0.backdrop = Backdrop() }
            await model.renderIdle()
            return model
        }

        var olds: [Double] = [], news: [Double] = []
        for round in 0..<10 {
            let before = await opened()
            var start = ContinuousClock.now
            #expect(await before.saveToRecents())
            let old = try await before.exportPNG()
            let oldTime = Self.milliseconds(start.duration(to: .now))

            let after = await opened()
            start = .now
            let new = try await after.exportAndKeep()
            let newTime = Self.milliseconds(start.duration(to: .now))
            #expect(await new.keeping.value)
            #expect(new.png == old, "The same picture is copied")
            // The first round warms both ways up.
            if round > 0 {
                olds.append(oldTime)
                news.append(newTime)
            }
        }
        let copy = Self.report("first_copy", olds: olds, news: news)
        #expect(copy.new < copy.old * 0.8, "Copy does not wait for Recent: \(copy.new) ms against \(copy.old) ms")
    }
}
