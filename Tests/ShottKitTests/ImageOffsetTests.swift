import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// One screenshot of several moved by itself on the backdrop (`ShotImage.offset`): stored as a share of the canvas,
/// applied after the arrangement. The frame grows so the padding stays equal (issue #57). One drag is one undo step.
@MainActor
struct ImageOffsetTests {
    private static let red: (UInt8, UInt8, UInt8) = (220, 30, 30)
    private static let blue: (UInt8, UInt8, UInt8) = (30, 60, 220)

    private func shot(_ color: (UInt8, UInt8, UInt8)) -> ShotImage {
        ShotImage(source: SourceImage(Fixtures.solid(width: 100, height: 100, color)))
    }

    /// Two 100 pixel squares side by side on a square green backdrop: a 260 pixel canvas with the row at x 30...230
    /// and y 80...180.
    private func document() -> ShotDocument {
        let backdrop = Backdrop(
            padding: 1, shadow: 0, innerRadius: 0, aspect: .square, fill: .solid(RGBA(0, 1, 0, 1)))
        return ShotDocument(
            images: [shot(Self.red), shot(Self.blue)], backdrop: backdrop, arrangement: Arrangement(gap: 0))
    }

    private func makeModel(_ document: ShotDocument) throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-offset-\(UUID().uuidString)", directoryHint: .isDirectory)
        let defaults = try #require(UserDefaults(suiteName: "ImageOffsetTests.\(UUID().uuidString)"))
        return EditorModel(
            document: document, recentID: UUID(), defaults: defaults, previewMaxPixel: 400,
            recents: RecentStore(
                directory: root.appending(path: "Recents"),
                photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops"))))
    }

    @Test func anOldEditDecodesWithNoOffset() throws {
        let old = """
            {"images":[{"id":"6F1C2B8E-0F5A-4B8E-9C1D-2A3B4C5D6E7F","crop":{"x":0,"y":0,"width":10,"height":10},\
            "redactions":[]},{"id":"7F1C2B8E-0F5A-4B8E-9C1D-2A3B4C5D6E7F",\
            "crop":{"x":0,"y":0,"width":10,"height":10},"redactions":[]}]}
            """
        var state = try JSONDecoder().decode(DocumentState.self, from: Data(old.utf8))
        #expect(state.images.map(\.offset) == [.zero, .zero])

        state.images[1].offset = ImageOffset(x: 0.25, y: -0.5)
        let again = try JSONDecoder().decode(DocumentState.self, from: try JSONEncoder().encode(state))
        #expect(again.images.map(\.offset) == [.zero, ImageOffset(x: 0.25, y: -0.5)])
    }

    /// Issue #57: a move separates that screenshot, and the backdrop grows so the padding around both stays equal.
    @Test func anOffsetMovesOneScreenshotAndThePaddingStaysEqual() {
        var doc = document()
        let before = Layout.composition(for: doc)
        #expect(before.size == PixelSize(width: 260, height: 260))
        doc.updateImage(doc.images[1].id) { $0.offset = ImageOffset(x: 0.1, y: -0.2) }
        let after = Layout.composition(for: doc)

        let gapX = after.placements[1].cardRect.minX - after.placements[0].cardRect.minX
        let wasX = before.placements[1].cardRect.minX - before.placements[0].cardRect.minX
        let gapY = after.placements[1].cardRect.minY - after.placements[0].cardRect.minY
        let wasY = before.placements[1].cardRect.minY - before.placements[0].cardRect.minY
        #expect(gapX - wasX == 26 && gapY - wasY == -52, "The move is that share of the canvas it left")
        #expect(after.placements[0].cardRect.size == before.placements[0].cardRect.size)
        expectEqualPadding(after)
    }

    /// The same share is the same gap on a taller canvas, so the move survives a new aspect.
    @Test func theOffsetIsAShareOfTheCanvas() {
        var doc = document()
        doc.updateImage(doc.images[0].id) { $0.offset = ImageOffset(x: 0, y: 0.1) }
        doc.backdrop?.aspect = .story9x16
        let moved = Layout.composition(for: doc)
        doc.resetImageAdjustments()
        let still = Layout.composition(for: doc)
        let gap = moved.placements[0].cardRect.minY - moved.placements[1].cardRect.minY
        let was = still.placements[0].cardRect.minY - still.placements[1].cardRect.minY
        #expect(Double(gap - was) == (0.1 * Double(still.size.height)).rounded())
        expectEqualPadding(moved)
        #expect(!doc.hasAdjustedImages)
    }

    /// A move past the old edge grows the canvas instead of pinning the card to it. The padding stays equal.
    @Test func anOffsetPastTheEdgeGrowsTheCanvas() {
        var doc = document()
        let id = doc.images[1].id
        doc.updateImage(id) { $0.offset = ImageOffset(x: 1, y: 1) }
        var layout = Layout.composition(for: doc)
        var card = layout.placements[1].cardRect
        #expect(layout.size.width > 260 && layout.size.height > 260)
        #expect(card.minX >= 0 && card.minY >= 0)
        #expect(card.maxX <= CGFloat(layout.size.width) && card.maxY <= CGFloat(layout.size.height))
        expectEqualPadding(layout)
        doc.updateImage(id) { $0.offset = ImageOffset(x: -1, y: -1) }
        layout = Layout.composition(for: doc)
        card = layout.placements[1].cardRect
        #expect(card.minX >= 0 && card.minY >= 0)
        expectEqualPadding(layout)
    }

    private func expectEqualPadding(_ layout: Composition) {
        let drawn = layout.placements.map { $0.cardRect.applying($0.transform) }
        let bounds = drawn.dropFirst().reduce(drawn[0]) { $0.union($1) }
        let left = bounds.minX
        let right = CGFloat(layout.size.width) - bounds.maxX
        let top = bounds.minY
        let bottom = CGFloat(layout.size.height) - bounds.maxY
        #expect(abs(left - right) <= 1 && abs(top - bottom) <= 1, "Padding differs: \(left) \(right) \(top) \(bottom)")
    }

    @Test func aDragStoresTheHeldOffset() {
        let doc = document()
        let id = doc.images[1].id
        let held = Layout.heldOffset(ImageOffset(x: 1, y: 0.005), of: id, in: doc)
        #expect(held == ImageOffset(x: 1, y: 0), "The frame grows, and y snaps back onto its place")
        #expect(Layout.heldOffset(held, of: id, in: doc) == held, "Holding it again changes nothing")
    }

    /// The render and the marks use the same placement: the screenshot's pixels and a point on it move together.
    @Test func theRenderAndTheMarksFollowTheMove() throws {
        var doc = document()
        let id = doc.images[1].id
        doc.updateImage(id) { $0.offset = ImageOffset(x: 0, y: 0.2) }
        let layout = Layout.composition(for: doc)
        let after = try #require(layout.placement(of: id))
        let other = layout.placements[0]
        #expect(after.cardRect.minY - other.cardRect.minY == 52, "The mark's card moved by that share")
        let mark = after.canvasPoint(of: CGPoint(x: 50, y: 50))
        #expect(abs(mark.x - after.cardRect.midX) < 1e-6 && abs(mark.y - after.cardRect.midY) < 1e-6)

        let grid = PixelGrid(try Renderer.render(doc))
        let at = grid.pixel(Int(after.cardRect.midX), Int(after.cardRect.midY))
        #expect(at.b > 200 && at.g < 100, "The screenshot is drawn on its card")
        let pad = grid.pixel(2, 2)
        #expect(pad.g == 255 && pad.b == 0, "The backdrop fills the equal padding")
    }

    @Test func aDragIsOneUndoStep() throws {
        let model = try makeModel(document())
        let id = model.document.images[1].id
        model.beginGesture()
        model.setImageOffset(ImageOffset(x: 0.02, y: 0.1), of: id)
        model.setImageOffset(ImageOffset(x: 0.05, y: 0.2), of: id)
        model.endGesture()
        #expect(model.document.images[1].offset == ImageOffset(x: 0.05, y: 0.2))

        model.undo()
        #expect(model.document.images[1].offset == .zero)
        #expect(!model.canUndo, "The drag was one step")
    }

    @Test func resetPositionsPutsEveryScreenshotBack() throws {
        let model = try makeModel(document())
        model.resetImagePositions()
        #expect(!model.canUndo, "Nothing was moved")
        for image in model.document.images {
            model.beginGesture()
            model.setImageOffset(ImageOffset(x: 0, y: 0.1), of: image.id)
            model.endGesture()
        }
        #expect(model.document.hasAdjustedImages)
        model.resetImagePositions()
        #expect(model.document.images.map(\.offset) == [.zero, .zero])
        model.undo()
        #expect(model.document.images.map(\.offset) == [ImageOffset(x: 0, y: 0.1), ImageOffset(x: 0, y: 0.1)])
    }

    @Test func theLastScreenshotLeftDropsItsMove() {
        var doc = document()
        doc.updateImage(doc.images[1].id) { $0.offset = ImageOffset(x: 0.1, y: 0.1) }
        doc.remove(doc.images[0].id)
        #expect(doc.images.map(\.offset) == [.zero])
    }

    @Test func oneScreenshotRendersTheGoldensWithAnOffsetSet() throws {
        for golden in GoldenRenderTests.cases {
            var doc = golden.doc
            doc.activeImage.offset = ImageOffset(x: 0.3, y: -0.3)
            let print = GoldenRenderTests.fingerprint(try Renderer.render(doc, maxPixel: golden.maxPixel))
            #expect(GoldenRenderTests.expected[golden.name] == print, "golden \(golden.name)=\(print)")
        }
    }

    @Test func aDragHoldsTheCanvasUntilTheFingerLifts() throws {
        let model = try makeModel(document())
        let start = Layout.composition(for: model.document)
        let card = start.placements[1].cardRect
        let move = model.beginPictureMove(atCanvas: CGPoint(x: card.midX, y: card.midY))
        model.beginGesture()
        model.movePicture(move!, byCanvas: CGSize(width: 80, height: 0))
        let during = Layout.composition(for: model.document, holding: model.compositionHold)
        #expect(during.size == start.size, "The frame stays put while the finger is down")
        model.endGesture()
        #expect(model.compositionHold == nil)
        #expect(model.document.images[1].offset.x > 0)
        let settled = Layout.composition(for: model.document)
        #expect(settled.size.width >= start.size.width)
    }

    @Test func zeroOffsetsChangeNoPlacement() {
        var doc = document()
        doc.arrangement = Arrangement(style: .cascade)
        let before = Layout.composition(for: doc)
        doc.updateImage(doc.images[0].id) { $0.offset = ImageOffset(x: 0.1, y: 0) }
        doc.resetImageAdjustments()
        #expect(Layout.composition(for: doc) == before)
    }
}
