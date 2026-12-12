import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// One screenshot of several resized and turned by itself (issue #52): `ShotImage.scale` and `rotation`, applied about
/// the card's center after the arrangement, so the card, its hidden areas and its marks go through one `Placement` in
/// the preview and the export alike.
@MainActor
struct ImageTransformTests {
    private static let red: (UInt8, UInt8, UInt8) = (220, 30, 30)
    private static let blue: (UInt8, UInt8, UInt8) = (30, 60, 220)

    private func shot(_ color: (UInt8, UInt8, UInt8)) -> ShotImage {
        ShotImage(source: SourceImage(Fixtures.solid(width: 100, height: 100, color)))
    }

    /// Two 100 pixel squares side by side on a square green backdrop: a 260 pixel canvas with the row at x 30...230
    /// and y 80...180, so the second card's center is (180, 130).
    private func document() -> ShotDocument {
        let backdrop = Backdrop(
            padding: 1, shadow: 0, innerRadius: 0, aspect: .square, fill: .solid(RGBA(0, 1, 0, 1)))
        return ShotDocument(
            images: [shot(Self.red), shot(Self.blue)], backdrop: backdrop, arrangement: Arrangement(gap: 0))
    }

    private func makeModel(_ document: ShotDocument) throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-transform-\(UUID().uuidString)", directoryHint: .isDirectory)
        let defaults = try #require(UserDefaults(suiteName: "ImageTransformTests.\(UUID().uuidString)"))
        return EditorModel(
            document: document, recentID: UUID(), defaults: defaults, previewMaxPixel: 400,
            recents: RecentStore(
                directory: root.appending(path: "Recents"),
                photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops"))))
    }

    @Test func anOldEditDecodesAtItsArrangedSizeAndAngle() throws {
        let old = """
            {"images":[{"id":"6F1C2B8E-0F5A-4B8E-9C1D-2A3B4C5D6E7F","crop":{"x":0,"y":0,"width":10,"height":10},\
            "redactions":[],"offset":{"x":0.1,"y":0}},{"id":"7F1C2B8E-0F5A-4B8E-9C1D-2A3B4C5D6E7F",\
            "crop":{"x":0,"y":0,"width":10,"height":10},"redactions":[]}]}
            """
        var state = try JSONDecoder().decode(DocumentState.self, from: Data(old.utf8))
        #expect(state.images.map(\.scale) == [1, 1])
        #expect(state.images.map(\.rotation) == [0, 0])
        #expect(state.images[0].offset == ImageOffset(x: 0.1, y: 0))

        state.images[1].scale = 1.5
        state.images[1].rotation = 0.7
        let again = try JSONDecoder().decode(DocumentState.self, from: try JSONEncoder().encode(state))
        #expect(again.images.map(\.scale) == [1, 1.5])
        #expect(again.images.map(\.rotation) == [0, 0.7])
    }

    /// Image pixel to canvas and back lands where it started, and the middle of the crop is the middle of the card.
    @Test func aPointRoundTripsThroughAResizedTurnedCard() throws {
        var doc = document()
        let id = doc.images[1].id
        let before = try #require(Layout.composition(for: doc).placement(of: id))
        doc.updateImage(id) {
            $0.scale = 1.2
            $0.rotation = 0.3
        }
        let after = try #require(Layout.composition(for: doc).placement(of: id))

        #expect(abs(after.scale - before.scale * 1.2) < 1e-9)
        #expect(abs(after.rotation - 0.3) < 1e-9)
        let middle = after.canvasPoint(of: CGPoint(x: 50, y: 50))
        #expect(abs(middle.x - 180) < 1e-6 && abs(middle.y - 130) < 1e-6, "Resized and turned about its center")
        for point in [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0), CGPoint(x: 17, y: 83), CGPoint(x: 140, y: -20)] {
            let back = after.imagePoint(of: after.canvasPoint(of: point))
            #expect(abs(back.x - point.x) < 1e-6 && abs(back.y - point.y) < 1e-6, "\(point) came back as \(back)")
            let drawn = Renderer.canvasPoint(of: PixelPoint(point), at: after)
            let placed = after.canvasPoint(of: point)
            #expect(abs(drawn.x - placed.x) < 1e-6 && abs(drawn.y - placed.y) < 1e-6, "The render places it there")
        }
        #expect(after.contains(CGPoint(x: 180, y: 130 - 55)), "A touch on the bigger card finds it")
        #expect(!before.contains(CGPoint(x: 180, y: 130 - 55)))
    }

    /// A card turned a quarter and half again as big: its hidden area and a line drawn on it are drawn where the turned
    /// card puts them, in the export, not where the card was.
    @Test func theHiddenAreaAndTheMarksTurnAndGrowWithTheCard() throws {
        var doc = document()
        let id = doc.images[1].id
        doc.updateImage(id) {
            // The top middle of the screenshot, in ink.
            $0.redactions = [Redaction(rect: PixelRect(x: 40, y: 2, width: 20, height: 16), style: .solid, tint: .ink)]
            // A white line through (20, 50), left of the middle.
            $0.strokes = [Stroke(points: [PixelPoint(x: 10, y: 50), PixelPoint(x: 30, y: 50)], width: 1, tint: .white)]
            $0.scale = 1.5
            $0.rotation = .pi / 2
        }
        let grid = PixelGrid(try Renderer.render(doc))

        // Turned a quarter clockwise about (180, 130) at 1.5 times: the top middle (50, 10) goes to (240, 130) and
        // (20, 50) goes to (180, 85).
        let box = grid.pixel(240, 130)
        #expect(box.r < 60 && box.g < 60 && box.b < 60, "The ink box turned to the right edge: \(box)")
        let line = grid.pixel(180, 85)
        #expect(line.r > 200 && line.g > 200 && line.b > 200, "The white line turned above the middle: \(line)")
        let unturned = grid.pixel(150, 130)
        #expect(unturned.b > 180 && unturned.r < 100, "Where the line was, the blue card shows: \(unturned)")
    }

    @Test func aScaleIsHeldBetweenAQuarterAndWhatTheCanvasHolds() {
        let doc = document()
        let id = doc.images[1].id
        #expect(abs(Layout.heldScale(10, of: id, in: doc) - 2.6) < 1e-9, "A 100 pixel card fills the 260 canvas")
        #expect(Layout.heldScale(0.01, of: id, in: doc) == Layout.minImageScale)
        #expect(Layout.heldScale(1.02, of: id, in: doc) == 1, "Near its own size it snaps back")
        #expect(Layout.heldScale(1.4, of: id, in: doc) == 1.4)

        var turned = doc
        turned.updateImage(id) { $0.rotation = .pi / 4 }
        let diagonal = 100 * 2.0.squareRoot()
        #expect(abs(Layout.heldScale(10, of: id, in: turned) - 260 / diagonal) < 1e-9, "A turned card fits too")
        turned.updateImage(id) { $0.scale = 10 }
        let card = Layout.composition(for: turned).placements[1]
        let drawn = card.cardRect.applying(card.transform)
        #expect(drawn.minX >= -1e-6 && drawn.maxX <= 260 + 1e-6, "The card stays on the canvas: \(drawn)")
    }

    @Test func aTurnSnapsOntoAQuarterTurn() {
        #expect(Layout.snappedRotation(.pi / 2 + 0.03) == .pi / 2)
        #expect(Layout.snappedRotation(-0.02) == 0)
        #expect(Layout.snappedRotation(.pi - 0.05) == .pi)
        #expect(abs(Layout.snappedRotation(0.3) - 0.3) < 1e-12, "A free angle stays")
        #expect(abs(Layout.snappedRotation(2 * .pi + 0.3) - 0.3) < 1e-9, "A whole turn is no turn")
        #expect(abs(Layout.snappedRotation(1.5 * .pi) + .pi / 2) < 1e-9, "Kept within a half turn either way")
    }

    /// Scale 1 and no turn touch nothing: the composition and the render are what they were.
    @Test func noOwnSizeOrTurnChangesNoPixel() throws {
        var doc = document()
        doc.arrangement = Arrangement(style: .cascade)
        let before = Layout.composition(for: doc)
        let print = GoldenRenderTests.fingerprint(try Renderer.render(doc))
        let id = doc.images[0].id
        doc.updateImage(id) {
            $0.scale = 1.3
            $0.rotation = 0.4
        }
        #expect(Layout.composition(for: doc) != before)
        doc.updateImage(id) { $0.resetAdjustments() }
        #expect(Layout.composition(for: doc) == before)
        #expect(GoldenRenderTests.fingerprint(try Renderer.render(doc)) == print)
    }

    @Test func oneScreenshotRendersTheGoldensWithASizeAndTurnSet() throws {
        for golden in GoldenRenderTests.cases {
            var doc = golden.doc
            doc.activeImage.scale = 1.7
            doc.activeImage.rotation = 0.5
            let print = GoldenRenderTests.fingerprint(try Renderer.render(doc, maxPixel: golden.maxPixel))
            #expect(GoldenRenderTests.expected[golden.name] == print, "golden \(golden.name)=\(print)")
        }
    }

    @Test func aResizeAndATurnAreOneUndoStepEach() throws {
        let model = try makeModel(document())
        let id = model.document.images[1].id
        model.beginGesture()
        model.setImageScale(1.2, of: id)
        model.setImageScale(1.5, of: id)
        model.endGesture()
        model.beginGesture()
        model.setImageRotation(0.2, of: id)
        model.setImageRotation(0.6, of: id)
        model.endGesture()
        #expect(model.document.images[1].scale == 1.5)
        #expect(model.document.images[1].rotation == 0.6)

        model.undo()
        #expect(model.document.images[1].rotation == 0)
        #expect(model.document.images[1].scale == 1.5)
        model.undo()
        #expect(model.document.images[1].scale == 1)
        #expect(!model.canUndo, "Each drag was one step")
    }

    /// Reset in the hold menu, and in the strip's menu, puts the screenshot back at its place, size and angle, as one
    /// step, and is offered only on a screenshot that was moved, resized or turned.
    @Test func resetPutsOneScreenshotBack() async throws {
        let model = try makeModel(document())
        let id = model.document.images[1].id
        model.activateImage(id)
        model.openHoldMenu(atCanvas: CGPoint(x: 180, y: 130))
        #expect(model.holdMenu?.items.contains(.resetImage) == false, "Nothing to put back")
        model.closeHoldMenu()

        model.beginGesture()
        model.setImageOffset(ImageOffset(x: 0, y: 0.1), of: id)
        model.setImageScale(0.8, of: id)
        model.setImageRotation(0.5, of: id)
        model.endGesture()
        #expect(model.document.images[1].isAdjusted)
        #expect(!model.document.images[0].isAdjusted)

        model.openHoldMenu(atCanvas: CGPoint(x: 180, y: 156))
        #expect(model.holdMenu?.items.last == .resetImage)
        await model.chooseFromHoldMenu(.resetImage)
        #expect(!model.document.hasAdjustedImages)
        model.undo()
        #expect(model.document.images[1].scale == 0.8)
        #expect(model.document.images[1].rotation == 0.5)
    }

    @Test func theLastScreenshotLeftDropsItsSizeAndTurn() {
        var doc = document()
        doc.updateImage(doc.images[1].id) {
            $0.scale = 2
            $0.rotation = 1
        }
        doc.remove(doc.images[0].id)
        #expect(!doc.images[0].isAdjusted)
    }

    /// The handles turn with the card, so a touch on the knob of a turned card finds it.
    @Test func theHandlesTurnWithTheCard() throws {
        var doc = document()
        let id = doc.images[1].id
        doc.updateImage(id) { $0.rotation = .pi / 2 }
        let placement = try #require(Layout.composition(for: doc).placement(of: id))
        let handles = ImageHandleGeometry(placement: placement, k: 1, zoom: 1)
        // A quarter turn clockwise takes the top left corner (130, 80) to the top right (230, 80).
        let corner = handles.point(of: .topLeading)
        #expect(abs(corner.x - 230) < 1e-6 && abs(corner.y - 80) < 1e-6, "\(corner)")
        // The knob sits off the top edge, which now faces right.
        let knob = handles.point(of: .rotate)
        #expect(abs(knob.x - (230 + ImageHandleGeometry.stem)) < 1e-6 && abs(knob.y - 130) < 1e-6, "\(knob)")
        let all = ImageHandleGeometry.Handle.allCases
        #expect(handles.handle(at: CGPoint(x: knob.x + 5, y: knob.y - 5), among: all) == .rotate)
        #expect(handles.handle(at: CGPoint(x: 180, y: 130), among: all) == nil, "The card's middle is no handle")
    }
}
