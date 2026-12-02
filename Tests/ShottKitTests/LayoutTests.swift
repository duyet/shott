import CoreGraphics
import Testing
@testable import Shott

struct LayoutTests {
    private func doc(padding: Double, aspect: Aspect = .auto, offsetX: Double = 0, offsetY: Double = 0) -> ShotDocument
    {
        RenderFixture.document(
            width: 1179, height: 2556,
            backdrop: Backdrop(padding: padding, aspect: aspect, offsetX: offsetX, offsetY: offsetY)
        )
    }

    @Test func noBackdropKeepsTheCropSize() {
        var document = RenderFixture.document(width: 100, height: 200)
        document.crop = PixelRect(x: 10, y: 20, width: 40, height: 50)
        let layout = Layout.canvas(for: document)
        #expect(layout.size == PixelSize(width: 40, height: 50))
        #expect(layout.imageRect == CGRect(x: 0, y: 0, width: 40, height: 50))
    }

    @Test func paddingIsAShareOfTheShortSide() {
        let layout = Layout.canvas(for: doc(padding: 1))
        let pad = Int((0.3 * 1179.0).rounded())
        #expect(layout.size == PixelSize(width: 1179 + 2 * pad, height: 2556 + 2 * pad))
        #expect(layout.imageRect.origin == CGPoint(x: pad, y: pad))
    }

    @Test func zeroPaddingKeepsTheImageSize() {
        #expect(Layout.canvas(for: doc(padding: 0)).size == PixelSize(width: 1179, height: 2556))
    }

    @Test(arguments: Aspect.allCases, [0.0, 0.5, 1.0])
    func aspectPresetsOnlyExpandTheCanvas(aspect: Aspect, padding: Double) throws {
        let base = Layout.canvas(for: doc(padding: padding)).size
        let layout = Layout.canvas(for: doc(padding: padding, aspect: aspect))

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
        let right = Layout.canvas(for: doc(padding: 0.5, offsetX: 1, offsetY: 1))
        #expect(Int(right.imageRect.maxX) == right.size.width)
        #expect(Int(right.imageRect.maxY) == right.size.height)
        let left = Layout.canvas(for: doc(padding: 0.5, offsetX: -1, offsetY: -1))
        #expect(left.imageRect.origin == .zero)
        let beyond = Layout.canvas(for: doc(padding: 0.5, offsetX: 9, offsetY: -9))
        #expect(Int(beyond.imageRect.maxX) == beyond.size.width)
        #expect(Int(beyond.imageRect.minY) == 0)
    }

    @Test func aFullSizeImageHasNoFreeSpaceToMoveIn() {
        let layout = Layout.canvas(for: doc(padding: 0, offsetX: 1))
        #expect(layout.imageRect.origin == .zero)
    }

    @Test func anOutOfBoundsCropFallsBackToTheWholeImage() {
        var document = RenderFixture.document(width: 100, height: 200)
        document.crop = PixelRect(x: 500, y: 500, width: 10, height: 10)
        #expect(Layout.canvas(for: document).size == PixelSize(width: 100, height: 200))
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
