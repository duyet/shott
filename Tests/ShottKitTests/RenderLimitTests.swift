import CoreGraphics
import Testing
@testable import Shott

struct RenderLimitTests {
    /// A long scrolling capture under a square backdrop asks for a canvas of about 900 MP. Allocating it took the app
    /// down on Copy. The output is held to the pixel budget and keeps its shape.
    @Test func aHugeCanvasIsScaledDownToThePixelBudget() {
        let square = Renderer.outputSize(canvas: PixelSize(width: 30000, height: 30000))
        #expect(square.width * square.height <= Renderer.maxOutputPixels)
        #expect(square.width == square.height)
        #expect(square.width > 6900, "Scaled to the budget, not further")

        let wide = Renderer.outputSize(canvas: PixelSize(width: 53334, height: 30000))
        #expect(wide.width * wide.height <= Renderer.maxOutputPixels)
        #expect(abs(Double(wide.width) / Double(wide.height) - 16.0 / 9.0) < 0.001)
    }

    /// The budget must never touch an ordinary export: a screenshot leaves at its own size.
    @Test func anOrdinaryScreenshotKeepsItsSize() {
        let phone = PixelSize(width: 1179, height: 2556)
        #expect(Renderer.outputSize(canvas: phone) == phone)
        let largestSource = PixelSize(width: 6000, height: 6000)
        #expect(Renderer.outputSize(canvas: largestSource) == largestSource)
        #expect(Renderer.outputSize(canvas: phone, maxPixel: 1200) == PixelSize(width: 554, height: 1200))
    }

    /// "Edit in Shott" is ended by iOS near 120 MB, so its renders use a smaller budget and keep the shape.
    @Test func theExtensionBudgetHoldsARenderToTwelveMegapixels() {
        let canvas = PixelSize(width: 5442, height: 5442)
        let size = Renderer.outputSize(canvas: canvas, budget: Renderer.extensionOutputPixels)
        #expect(size.width * size.height <= Renderer.extensionOutputPixels)
        #expect(size.width == size.height)
        #expect(size.width > 3400, "Scaled to the budget, not further")
        let phone = PixelSize(width: 1179, height: 2556)
        #expect(Renderer.outputSize(canvas: phone, budget: Renderer.extensionOutputPixels) == phone)
        #expect(Renderer.appOutputPixels > Renderer.extensionOutputPixels)
    }

    /// The size the editor shows is the size that is exported.
    @Test func theRenderComesOutAtTheReportedSize() throws {
        let document = RenderFixture.document(width: 300, height: 600, backdrop: Backdrop())
        let image = try Renderer.render(document)
        let size = Renderer.outputSize(canvas: Layout.composition(for: document).size)
        #expect(image.width == size.width)
        #expect(image.height == size.height)
    }
}
