import CoreGraphics
import Testing
@testable import Shott

struct RenderTests {
    private func render(_ backdrop: Backdrop?, width: Int = 100, height: Int = 200, maxPixel: Int? = nil) throws
        -> CGImage
    {
        try Renderer.render(
            RenderFixture.document(width: width, height: height, backdrop: backdrop), maxPixel: maxPixel)
    }

    @Test func paddingTenPercentGivesTheExpectedPixelSize() throws {
        let image = try render(Backdrop(padding: 0.1))
        #expect(image.width == 106 && image.height == 206)
    }

    @Test func noBackdropRendersTheCropOnly() throws {
        var document = RenderFixture.document(width: 100, height: 200)
        document.crop = PixelRect(x: 10, y: 20, width: 40, height: 50)
        let image = try Renderer.render(document)
        #expect(image.width == 40 && image.height == 50)
    }

    @Test func maxPixelCapsTheLongestSideAndNeverUpscales() throws {
        let backdrop = Backdrop(padding: 0.5)
        let canvas = Layout.canvas(for: RenderFixture.document(width: 1179, height: 2556, backdrop: backdrop)).size
        let preview = try render(backdrop, width: 1179, height: 2556, maxPixel: 1200)
        #expect(max(preview.width, preview.height) == 1200)
        let ratio = Double(canvas.width) / Double(canvas.height)
        #expect(abs(Double(preview.width) / Double(preview.height) - ratio) < 0.01)

        let small = try render(backdrop, maxPixel: 5000)
        let full = try render(backdrop)
        #expect(small.width == full.width && small.height == full.height)
    }

    @Test func screenshotPixelsLandAtTheImageRect() throws {
        let image = try render(Backdrop(padding: 0.1, shadow: 0, innerRadius: 0, fill: .solid(RGBA(0, 0, 1, 1))))
        let grid = PixelGrid(image)
        let center = grid.pixel(53, 103)
        #expect(
            center.r == Int(RenderFixture.orange.r) && center.g == Int(RenderFixture.orange.g)
                && center.b == Int(RenderFixture.orange.b))
        let corner = grid.pixel(1, 1)
        #expect(corner.b == 255 && corner.r == 0)
    }

    @Test func cornersAreTransparentWhenTheOuterRadiusIsSet() throws {
        let rounded = PixelGrid(try render(Backdrop(padding: 0.1, outerRadius: 0.5, fill: .solid(RGBA(1, 0, 0, 1)))))
        #expect(rounded.pixel(0, 0).a == 0)
        #expect(rounded.pixel(rounded.width - 1, rounded.height - 1).a == 0)
        #expect(rounded.pixel(rounded.width / 2, 1).a == 255)

        let square = PixelGrid(try render(Backdrop(padding: 0.1, outerRadius: 0, fill: .solid(RGBA(1, 0, 0, 1)))))
        #expect(square.pixel(0, 0).a == 255)
    }

    @Test func innerRadiusRoundsTheScreenshotCorners() throws {
        let grid = PixelGrid(
            try render(Backdrop(padding: 0.2, shadow: 0, innerRadius: 1, fill: .solid(RGBA(0, 0, 1, 1)))))
        // padding 0.2 of the 100px short side is 6px; the image starts at (6, 6).
        let corner = grid.pixel(6, 6)
        #expect(corner.b > 200 && corner.r < 40)
        let inside = grid.pixel(6 + 50, 6 + 100)
        #expect(inside.r > 200)
    }

    @Test func shadowFallsBelowTheImageMoreThanAbove() throws {
        func column(shadow: Double) throws -> (above: Int, below: Int) {
            let grid = PixelGrid(
                try render(Backdrop(padding: 1, shadow: shadow, innerRadius: 0, fill: .solid(RGBA(1, 1, 1, 1)))))
            // padding 1 is 30px: the image spans y 30..<230 in a 260px canvas.
            return (grid.pixel(80, 25).r, grid.pixel(80, 235).r)
        }
        let none = try column(shadow: 0)
        #expect(none.above == 255 && none.below == 255)
        let heavy = try column(shadow: 1)
        #expect(heavy.below < 245)
        #expect(heavy.below + 8 < heavy.above)
    }

    @Test func insetDrawsAFrostedFrameAroundTheImage() throws {
        let plain = PixelGrid(
            try render(Backdrop(padding: 1, shadow: 0, inset: 0, innerRadius: 0, fill: .solid(RGBA(0, 0, 0, 1)))))
        let framed = PixelGrid(
            try render(Backdrop(padding: 1, shadow: 0, inset: 1, innerRadius: 0, fill: .solid(RGBA(0, 0, 0, 1)))))
        // 4px left of the image edge (x = 30), inside the 10px frame.
        #expect(plain.pixel(26, 130).r == 0)
        #expect(framed.pixel(26, 130).r > 40)
        #expect(framed.pixel(5, 130).r == 0)
    }

    @Test func linearGradientRunsFirstToLastStopAndSwapReversesIt() throws {
        func edges(
            swapped: Bool
        ) throws -> (left: (r: Int, g: Int, b: Int, a: Int), right: (r: Int, g: Int, b: Int, a: Int)) {
            let backdrop = Backdrop(
                padding: 1, shadow: 0, fill: .gradient(presetID: "ocean", style: .linear, swapped: swapped, angle: 90))
            let grid = PixelGrid(try render(backdrop))
            return (grid.pixel(0, 1), grid.pixel(grid.width - 1, 1))
        }
        let ocean = BackdropPresets.gradients[0].colors
        func close(_ p: (r: Int, g: Int, b: Int, a: Int), _ c: RGBA) -> Bool {
            abs(p.r - Int((c.r * 255).rounded())) <= 6 && abs(p.g - Int((c.g * 255).rounded())) <= 6
                && abs(p.b - Int((c.b * 255).rounded())) <= 6
        }
        let normal = try edges(swapped: false)
        #expect(close(normal.left, ocean.first!) && close(normal.right, ocean.last!))
        let swapped = try edges(swapped: true)
        #expect(close(swapped.left, ocean.last!) && close(swapped.right, ocean.first!))
    }

    @Test func swappedGradientHasItsStopsReversed() throws {
        for preset in BackdropPresets.gradients {
            let normal = BackdropRenderer.gradientColors(presetID: preset.id, swapped: false)
            let swapped = BackdropRenderer.gradientColors(presetID: preset.id, swapped: true)
            #expect(normal == preset.colors)
            #expect(swapped == normal.reversed())
        }
    }

    @Test func unknownGradientIDFallsBackToTheFirstPreset() throws {
        #expect(
            BackdropRenderer.gradientColors(presetID: "nope", swapped: false) == BackdropPresets.gradients[0].colors)
    }

    @Test func aMissingWallpaperFallsBackToTheFirstGradient() throws {
        let fallback = Backdrop(
            padding: 1, shadow: 0,
            fill: .gradient(presetID: BackdropPresets.gradients[0].id, style: .linear, swapped: false, angle: 0))
        let missing = Backdrop(padding: 1, shadow: 0, fill: .wallpaper(wallpaperID: "no-such-wallpaper", blur: 0.5))
        let expected = PixelGrid(try render(fallback))
        let actual = PixelGrid(try render(missing))
        for (x, y) in [(2, 2), (80, 3), (3, 250)] {
            #expect(actual.pixel(x, y) == expected.pixel(x, y))
        }
    }

    @Test func meshRotationChangesTheCorners() throws {
        let colors = BackdropPresets.gradients[1].colors
        let upright = PixelGrid(try BackdropRenderer.meshImage(colors, angle: 0))
        let turned = PixelGrid(try BackdropRenderer.meshImage(colors, angle: 180))
        let last = upright.width - 1
        let a = upright.pixel(0, 0), b = turned.pixel(last, last)
        #expect(abs(a.r - b.r) <= 1 && abs(a.g - b.g) <= 1 && abs(a.b - b.b) <= 1)
        #expect(upright.pixel(0, 0) != upright.pixel(last, last))
    }

    @Test func redactionsAreClippedAndShiftedIntoTheCrop() throws {
        let crop = PixelRect(x: 10, y: 20, width: 50, height: 50)
        let inside = Redaction(rect: PixelRect(x: 0, y: 0, width: 30, height: 40), style: .erase)
        let outside = Redaction(rect: PixelRect(x: 0, y: 0, width: 5, height: 5), style: .pixelate)
        let text = Redaction(
            rect: PixelRect(x: 20, y: 30, width: 20, height: 10), style: .blur,
            target: .text(boxes: [
                PixelRect(x: 22, y: 31, width: 4, height: 4), PixelRect(x: 0, y: 0, width: 3, height: 3),
            ])
        )
        let local = Renderer.cropLocalRedactions([inside, outside, text], crop: crop)

        #expect(local.count == 2)
        #expect(local[0].id == inside.id && local[0].rect == PixelRect(x: 0, y: 0, width: 20, height: 20))
        #expect(local[1].rect == PixelRect(x: 10, y: 10, width: 20, height: 10))
        #expect(local[1].target == .text(boxes: [PixelRect(x: 12, y: 11, width: 4, height: 4)]))
    }

    @Test func aBitmapThatCannotBeMadeThrowsInsteadOfCrashing() {
        #expect(throws: RasterError.cannotAllocate(width: 0, height: 0)) { try Raster.makeContext(width: 0, height: 0) }
    }

    @Test func aWordCutByTheCropKeepsItsWholeMargin() {
        let crop = PixelRect(x: 5, y: 40, width: 100, height: 60)
        let word = PixelRect(x: 20, y: 10, width: 40, height: 40)
        let text = Redaction(
            rect: PixelRect(x: 0, y: 0, width: 100, height: 60), style: .solid, target: .text(boxes: [word]))
        let local = Renderer.cropLocalRedactions([text], crop: crop)
        #expect(local.first?.target == .text(boxes: [PixelRect(x: 15, y: -30, width: 40, height: 40)]))
    }

    @Test func aWordJustOutsideTheCropStillCoversItsMargin() {
        let crop = PixelRect(x: 0, y: 40, width: 100, height: 60)
        let near = PixelRect(x: 20, y: -5, width: 40, height: 40)
        let far = PixelRect(x: 20, y: -30, width: 40, height: 40)
        let text = Redaction(
            rect: PixelRect(x: 0, y: 0, width: 100, height: 60), style: .solid, target: .text(boxes: [near, far]))
        let local = Renderer.cropLocalRedactions([text], crop: crop)
        #expect(local.first?.target == .text(boxes: [PixelRect(x: 20, y: -45, width: 40, height: 40)]))
    }

    @Test func aCroppedTextBoxHidesWhatTheUncroppedOneHides() throws {
        let source = SourceImage(Fixtures.noise(width: 120, height: 120))
        var document = ShotDocument(source: source)
        document.redactions = [
            Redaction(
                rect: PixelRect(x: 20, y: 10, width: 60, height: 40), style: .solid,
                target: .text(boxes: [PixelRect(x: 20, y: 10, width: 60, height: 40)]), tint: .ink)
        ]
        let uncropped = Fixtures.pixels(try Renderer.render(document))
        document.crop = PixelRect(x: 0, y: 40, width: 120, height: 80)
        let cropped = Fixtures.pixels(try Renderer.render(document))
        let rowBytes = 120 * 4
        // Uncropped rows 40..<80 are cropped rows 0..<40.
        #expect(Array(uncropped[(40 * rowBytes)..<(80 * rowBytes)]) == Array(cropped[0..<(40 * rowBytes)]))
    }
}
