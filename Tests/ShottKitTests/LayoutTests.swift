import CoreGraphics
import Testing
@testable import Shott

struct LayoutTests {
    private func doc(
        padding: Double, inset: Double = 0, aspect: Aspect = .auto, offsetX: Double = 0, offsetY: Double = 0
    ) -> ShotDocument {
        RenderFixture.document(
            width: 1179, height: 2556,
            backdrop: Backdrop(padding: padding, inset: inset, aspect: aspect, offsetX: offsetX, offsetY: offsetY)
        )
    }

    /// The inset in pixels at full slider: a share of the 1179 px short side.
    private var maxInsetPx: Int { Int((Layout.insetFraction * 1179.0).rounded()) }

    @Test func noBackdropKeepsTheCropSize() {
        var document = RenderFixture.document(width: 100, height: 200)
        document.activeImage.crop = PixelRect(x: 10, y: 20, width: 40, height: 50)
        let layout = RenderFixture.canvas(document)
        #expect(layout.size == PixelSize(width: 40, height: 50))
        #expect(layout.imageRect == CGRect(x: 0, y: 0, width: 40, height: 50))
    }

    @Test func paddingIsAShareOfTheShortSide() {
        let layout = RenderFixture.canvas(doc(padding: 1))
        let pad = Int((0.3 * 1179.0).rounded())
        #expect(layout.size == PixelSize(width: 1179 + 2 * pad, height: 2556 + 2 * pad))
        #expect(layout.imageRect.origin == CGPoint(x: pad, y: pad))
    }

    @Test func insetGrowsTheCanvasByTwiceTheInsetAndLeavesTheImageAtTheCropSize() {
        let plain = RenderFixture.canvas(doc(padding: 0.5))
        let inset = RenderFixture.canvas(doc(padding: 0.5, inset: 1))
        let px = maxInsetPx
        #expect(inset.size.width == plain.size.width + 2 * px)
        #expect(inset.size.height == plain.size.height + 2 * px)
        #expect(inset.imageRect.size == CGSize(width: 1179, height: 2556))
        #expect(inset.cardRect.size == CGSize(width: 1179 + 2 * px, height: 2556 + 2 * px))
        #expect(inset.imageRect == inset.cardRect.insetBy(dx: Double(px), dy: Double(px)))
    }

    @Test func insetLeavesThePaddingOutsideTheCardUnchanged() {
        let pad = Int((0.3 * 1179.0).rounded())
        let layout = RenderFixture.canvas(doc(padding: 1, inset: 1))
        #expect(layout.cardRect.origin == CGPoint(x: pad, y: pad))
        #expect(Int(layout.size.width) - Int(layout.cardRect.maxX) == pad)
        #expect(Int(layout.size.height) - Int(layout.cardRect.maxY) == pad)
    }

    @Test func noInsetMakesTheCardTheImage() {
        let layout = RenderFixture.canvas(doc(padding: 0.5))
        #expect(layout.cardRect == layout.imageRect)
    }

    @Test(arguments: Aspect.allCases)
    func theCardStaysCenteredAndInsideTheCanvasWithAnyAspect(aspect: Aspect) {
        let layout = RenderFixture.canvas(doc(padding: 0.5, inset: 1, aspect: aspect))
        #expect(layout.cardRect.minX >= 0 && layout.cardRect.minY >= 0)
        #expect(layout.cardRect.maxX <= Double(layout.size.width))
        #expect(layout.cardRect.maxY <= Double(layout.size.height))
        #expect(abs(layout.cardRect.midX * 2 - Double(layout.size.width)) <= 1)
        #expect(abs(layout.cardRect.midY * 2 - Double(layout.size.height)) <= 1)
    }

    @Test func zeroPaddingKeepsTheImageSize() {
        #expect(Layout.composition(for: doc(padding: 0)).size == PixelSize(width: 1179, height: 2556))
    }

    @Test(arguments: Aspect.allCases, [0.0, 0.5, 1.0])
    func aspectPresetsOnlyExpandTheCanvas(aspect: Aspect, padding: Double) throws {
        let base = Layout.composition(for: doc(padding: padding)).size
        let layout = RenderFixture.canvas(doc(padding: padding, aspect: aspect))

        #expect(layout.size.width >= base.width && layout.size.height >= base.height)
        #expect(layout.imageRect.minX >= 0 && layout.imageRect.minY >= 0)
        #expect(
            layout.imageRect.maxX <= Double(layout.size.width) && layout.imageRect.maxY <= Double(layout.size.height))
        if let ratio = Layout.ratio(of: aspect) {
            let actual = Double(layout.size.width) / Double(layout.size.height)
            #expect(abs(actual - ratio) < 2.0 / Double(min(layout.size.width, layout.size.height)))
        } else {
            #expect(layout.size == base)
        }
        #expect(abs(layout.imageRect.midX * 2 - Double(layout.size.width)) <= 1)
        #expect(abs(layout.imageRect.midY * 2 - Double(layout.size.height)) <= 1)
    }

    @Test func offsetMovesTheImageWithinTheFreeSpaceOnly() {
        let right = RenderFixture.canvas(doc(padding: 0.5, offsetX: 1, offsetY: 1))
        #expect(Int(right.imageRect.maxX) == right.size.width)
        #expect(Int(right.imageRect.maxY) == right.size.height)
        let left = RenderFixture.canvas(doc(padding: 0.5, offsetX: -1, offsetY: -1))
        #expect(left.imageRect.origin == .zero)
        let beyond = RenderFixture.canvas(doc(padding: 0.5, offsetX: 9, offsetY: -9))
        #expect(Int(beyond.imageRect.maxX) == beyond.size.width)
        #expect(Int(beyond.imageRect.minY) == 0)
    }

    @Test func offsetMovesTheWholeCardAndTheImageStaysInsideIt() {
        let layout = RenderFixture.canvas(doc(padding: 0.5, inset: 1, offsetX: 1, offsetY: 1))
        #expect(Int(layout.cardRect.maxX) == layout.size.width)
        #expect(Int(layout.cardRect.maxY) == layout.size.height)
        #expect(layout.imageRect == layout.cardRect.insetBy(dx: Double(maxInsetPx), dy: Double(maxInsetPx)))
    }

    @Test func aFullSizeImageHasNoFreeSpaceToMoveIn() {
        let layout = RenderFixture.canvas(doc(padding: 0, offsetX: 1))
        #expect(layout.imageRect.origin == .zero)
    }

    @Test func anOutOfBoundsCropFallsBackToTheWholeImage() {
        var document = RenderFixture.document(width: 100, height: 200)
        document.activeImage.crop = PixelRect(x: 500, y: 500, width: 10, height: 10)
        #expect(Layout.composition(for: document).size == PixelSize(width: 100, height: 200))
    }

    @Test func draggingTheScreenshotMovesItAcrossTheRoomAndSnapsToTheCenter() {
        // 200 px of room: a 100 px drag reaches the edge, and farther stays there.
        #expect(Layout.movedOffset(from: 0, by: 100, free: 200) == 1)
        #expect(Layout.movedOffset(from: 0, by: -500, free: 200) == -1)
        #expect(Layout.movedOffset(from: 0.5, by: -25, free: 200) == 0.25)
        // Close to the middle it lands exactly centered, so Recenter is not needed after a rough drag.
        #expect(Layout.movedOffset(from: 0.5, by: -49, free: 200) == 0)
        // No room on an axis: nothing moves.
        #expect(Layout.movedOffset(from: 0.7, by: 40, free: 0) == 0)
    }
}
