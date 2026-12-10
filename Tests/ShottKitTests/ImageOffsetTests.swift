import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// One screenshot of several moved by itself on the backdrop (`ShotImage.offset`): stored as a share of the canvas,
/// applied after the arrangement, held on the canvas, and one undo step a drag.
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

    /// An edit saved before a screenshot could be moved has no offset. It opens with every screenshot in its place,
    /// and an offset that was saved comes back.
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

    /// The offset is a share of the canvas and moves that screenshot alone: the canvas keeps its size, the other
    /// screenshot its place, and the group the backdrop moves stays where it was.
    @Test func anOffsetMovesOneScreenshotAfterTheArrangement() {
        var doc = document()
        let before = Layout.composition(for: doc)
        #expect(before.size == PixelSize(width: 260, height: 260))
        doc.updateImage(doc.images[1].id) { $0.offset = ImageOffset(x: 0.1, y: -0.2) }
        let after = Layout.composition(for: doc)

        #expect(after.size == before.size)
        #expect(after.group == before.group)
        #expect(after.placements[0] == before.placements[0])
        #expect(after.placements[1].cardRect == before.placements[1].cardRect.offsetBy(dx: 26, dy: -52))
        #expect(after.placements[1].imageRect == before.placements[1].imageRect.offsetBy(dx: 26, dy: -52))
    }

    /// The same share is the same part of a bigger canvas, so the move survives a new padding or aspect.
    @Test func theOffsetIsAShareOfTheCanvas() {
        var doc = document()
        doc.updateImage(doc.images[0].id) { $0.offset = ImageOffset(x: 0, y: 0.1) }
        doc.backdrop?.aspect = .story9x16
        let moved = Layout.composition(for: doc)
        doc.resetImageOffsets()
        let still = Layout.composition(for: doc)
        let dy = moved.placements[0].cardRect.minY - still.placements[0].cardRect.minY
        #expect(Double(dy) == (0.1 * Double(moved.size.height)).rounded())
        #expect(!doc.hasMovedImages)
    }

    /// A screenshot never leaves the canvas, however far its offset says.
    @Test func anOffsetIsHeldOnTheCanvas() {
        var doc = document()
        let id = doc.images[1].id
        doc.updateImage(id) { $0.offset = ImageOffset(x: 1, y: 1) }
        var card = Layout.composition(for: doc).placements[1].cardRect
        #expect(card.maxX == 260 && card.maxY == 260)
        doc.updateImage(id) { $0.offset = ImageOffset(x: -1, y: -1) }
        card = Layout.composition(for: doc).placements[1].cardRect
        #expect(card.minX == 0 && card.minY == 0)
    }

    /// What a drag stores is where the screenshot is, so the next drag starts there, and a move that ends near the
    /// screenshot's own place snaps onto it.
    @Test func aDragStoresTheHeldOffset() {
        let doc = document()
        let id = doc.images[1].id
        let held = Layout.heldOffset(ImageOffset(x: 1, y: 0.005), of: id, in: doc)
        #expect(held == ImageOffset(x: 30.0 / 260.0, y: 0), "30 pixels of room to the right, and y snaps back")
        #expect(Layout.heldOffset(held, of: id, in: doc) == held, "Holding it again changes nothing")
    }

    /// The render and the marks use the same placement: the screenshot's pixels and a point on it move together.
    @Test func theRenderAndTheMarksFollowTheMove() throws {
        var doc = document()
        let id = doc.images[1].id
        let before = try #require(Layout.composition(for: doc).placement(of: id))
        doc.updateImage(id) { $0.offset = ImageOffset(x: 0, y: 0.2) }
        let after = try #require(Layout.composition(for: doc).placement(of: id))
        let mark = CGPoint(x: 50, y: 50)
        #expect(after.canvasPoint(of: mark) == before.canvasPoint(of: mark).applying(.init(translationX: 0, y: 52)))

        let grid = PixelGrid(try Renderer.render(doc))
        let top = grid.pixel(180, 90)
        #expect(top.g == 255 && top.b == 0, "The backdrop shows where the screenshot was")
        let low = grid.pixel(180, 220)
        #expect(low.b > 200 && low.g < 100, "The screenshot is drawn where it was moved to")
    }

    /// A drag is one undo step, however many times the finger moved.
    @Test func aDragIsOneUndoStep() throws {
        let model = try makeModel(document())
        let id = model.document.images[1].id
        model.beginGesture()
        model.setImageOffset(ImageOffset(x: 0.02, y: 0.1), of: id)
        model.setImageOffset(ImageOffset(x: 0.05, y: 0.2), of: id)
        model.endGesture()
        #expect(model.document.images[1].offset == ImageOffset(x: 13.0 / 260.0, y: 52.0 / 260.0))

        model.undo()
        #expect(model.document.images[1].offset == .zero)
        #expect(!model.canUndo, "The drag was one step")
    }

    /// Reset positions puts every screenshot back as one undo step, and does nothing when none was moved.
    @Test func resetPositionsPutsEveryScreenshotBack() throws {
        let model = try makeModel(document())
        model.resetImagePositions()
        #expect(!model.canUndo, "Nothing was moved")
        for image in model.document.images {
            model.beginGesture()
            model.setImageOffset(ImageOffset(x: 0, y: 0.1), of: image.id)
            model.endGesture()
        }
        #expect(model.document.hasMovedImages)
        model.resetImagePositions()
        #expect(model.document.images.map(\.offset) == [.zero, .zero])
        model.undo()
        #expect(model.document.images.map(\.offset) == [ImageOffset(x: 0, y: 0.1), ImageOffset(x: 0, y: 0.1)])
    }

    /// One screenshot is placed by the backdrop alone, so the last one left drops its own move.
    @Test func theLastScreenshotLeftDropsItsMove() {
        var doc = document()
        doc.updateImage(doc.images[1].id) { $0.offset = ImageOffset(x: 0.1, y: 0.1) }
        doc.remove(doc.images[0].id)
        #expect(doc.images.map(\.offset) == [.zero])
    }

    /// One screenshot ignores an offset: every golden render keeps its exact pixels with one set.
    @Test func oneScreenshotRendersTheGoldensWithAnOffsetSet() throws {
        for golden in GoldenRenderTests.cases {
            var doc = golden.doc
            doc.activeImage.offset = ImageOffset(x: 0.3, y: -0.3)
            let print = GoldenRenderTests.fingerprint(try Renderer.render(doc, maxPixel: golden.maxPixel))
            #expect(GoldenRenderTests.expected[golden.name] == print, "golden \(golden.name)=\(print)")
        }
    }

    /// Several screenshots nobody moved are laid out as they were before a screenshot could be moved.
    @Test func zeroOffsetsChangeNoPlacement() {
        var doc = document()
        doc.arrangement = Arrangement(style: .cascade)
        let before = Layout.composition(for: doc)
        doc.updateImage(doc.images[0].id) { $0.offset = ImageOffset(x: 0.1, y: 0) }
        doc.resetImageOffsets()
        #expect(Layout.composition(for: doc) == before)
    }
}
