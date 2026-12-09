import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// A drag on a note, an arrow, a line or a box lifts it off the preview: the preview renders once without it when the
/// drag starts and once with it when the drag ends, and the canvas moves the mark's own layer in between. A move used
/// to render the whole picture on every touch, so the content trailed its outline (docs/design/canvas-marks.md,
/// "Lifted marks").
@MainActor
struct LiveDragPerfTests {
    private static let steps = 30

    private func makeModel() throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-live-drag-\(UUID().uuidString)", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let defaults = try #require(UserDefaults(suiteName: "LiveDragPerfTests.\(UUID().uuidString)"))
        let source = SourceImage(RenderFixture.image(width: 600, height: 1200))
        return EditorModel(source: source, defaults: defaults, recents: recents)
    }

    private struct Count {
        var lift = 0
        var moves = 0
        var land = 0
        var layers = 0
        var slowestStepMs = 0.0
    }

    /// Runs one drag: `begin`, then `steps` moves with every render let finish after each, then `end`. Counts the
    /// whole-preview renders of each phase and the mark layers drawn, and prints them as a perf line.
    private func drag(
        _ name: String, _ model: EditorModel, begin: () throws -> Void, move: (Int) -> Void, end: () async -> Void
    ) async throws -> Count {
        await model.renderIdle()
        var count = Count()
        let renders = model.previewRenders
        let layers = model.layerRenders
        try begin()
        await model.renderIdle()
        count.lift = model.previewRenders - renders
        let clock = ContinuousClock()
        for step in 1...Self.steps {
            let started = clock.now
            move(step)
            await model.renderIdle()
            let elapsed = started.duration(to: clock.now)
            let ms = Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15
            count.slowestStepMs = max(count.slowestStepMs, ms)
        }
        count.moves = model.previewRenders - renders - count.lift
        await end()
        await model.renderIdle()
        count.land = model.previewRenders - renders - count.lift - count.moves
        count.layers = model.layerRenders - layers
        let key = "live_drag_\(name)"
        print(
            "perf \(key)_lift_renders=\(count.lift) \(key)_move_renders=\(count.moves) \(key)_land_renders=\(count.land)"
                + " \(key)_layer_renders=\(count.layers)"
                + " \(key)_slowest_step_ms=\(String(format: "%.1f", count.slowestStepMs))")
        #expect(model.lift == nil, "The lift is let go once the preview has the mark")
        #expect(model.previewDocument == model.document, "The preview on screen has the mark where the drag left it")
        return count
    }

    @Test func movingANoteRendersThePreviewOnlyAtItsEnds() async throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 300, y: 300))
        let id = try #require(model.selectedTextID)
        var origin: TextNote?
        let count = try await drag(
            "note", model,
            begin: { origin = try #require(model.beginTextReshape(id)) },
            move: { step in
                guard var next = origin else { return }
                next.center = PixelPoint(x: 300 + Double(step) * 5, y: 300 + Double(step) * 3)
                model.setText(next)
            },
            end: { model.finishTextGesture() })
        #expect(count.lift == 1, "The preview renders once without the note")
        #expect(count.moves == 0, "No move renders the whole picture")
        #expect(count.land == 1, "The preview renders once with the note where it landed")
        #expect(count.layers == 1, "A move shifts the note's layer and never draws it again")
        #expect(model.selectedText?.center == PixelPoint(x: 450, y: 390))
        model.undo()
        #expect(model.selectedText?.center == PixelPoint(x: 300, y: 300), "The drag is one undo step")
    }

    /// Typing in a note lifts it the same way: the text view on the canvas takes the letters over the note's own
    /// layer, so a letter draws the note alone and never the whole picture, and the end of the typing renders once.
    @Test func typingInANoteRendersThePreviewOnlyAtItsEnds() async throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 300, y: 300))
        let id = try #require(model.selectedTextID)
        let words = "Look here, this moved again!!!"
        #expect(words.count == Self.steps)
        let count = try await drag(
            "typing", model,
            begin: { model.editText(id) },
            move: { step in model.setTextString(String(words.prefix(step))) },
            end: { model.finishEditingText() })
        #expect(count.lift == 1, "The preview renders once without the note being typed in")
        #expect(count.moves == 0, "No letter renders the whole picture")
        #expect(count.land == 1, "The preview renders once with the typed words")
        #expect(count.layers <= Self.steps + 1, "Each letter draws the note alone, at most once")
        #expect(model.selectedText?.string == words)
        model.undo()
        #expect(model.selectedText?.string == TextNote.placeholder, "The typing is one undo step")
    }

    @Test func movingAnArrowRendersThePreviewOnlyAtItsEnds() async throws {
        let model = try makeModel()
        let drawn = model.beginArrow(at: PixelPoint(x: 100, y: 200))
        model.setArrow(drawn.moving(end: PixelPoint(x: 400, y: 600)))
        model.finishArrowGesture()
        let id = try #require(model.selectedArrowID)
        var origin: Arrow?
        let count = try await drag(
            "arrow", model,
            begin: { origin = try #require(model.beginArrowReshape(id)) },
            move: { step in
                guard let origin else { return }
                model.setArrow(origin.moved(by: CGSize(width: Double(step) * 4, height: Double(step) * 2)))
            },
            end: { model.finishArrowGesture() })
        #expect(count.lift == 1 && count.moves == 0 && count.land == 1)
        #expect(count.layers == 1, "A move shifts the arrow's layer and never draws it again")
        #expect(model.selectedArrow?.start == PixelPoint(x: 220, y: 260))
    }

    @Test func movingALineRendersThePreviewOnlyAtItsEnds() async throws {
        let model = try makeModel()
        model.open(.draw)
        model.addStroke([PixelPoint(x: 50, y: 100), PixelPoint(x: 250, y: 180), PixelPoint(x: 450, y: 100)])
        model.panel = nil
        let line = try #require(model.document.activeImage.strokes.first)
        var origin: Stroke?
        let count = try await drag(
            "line", model,
            begin: { origin = try #require(model.beginStrokeMove(line.id)) },
            move: { step in
                guard let origin else { return }
                model.setStroke(origin.moved(by: CGSize(width: Double(step) * 3, height: Double(step) * 6)))
            },
            end: { model.endGesture() })
        #expect(count.lift == 1 && count.moves == 0 && count.land == 1)
        #expect(count.layers == 1, "A move shifts the line's layer and never draws it again")
        #expect(model.document.activeImage.strokes.first?.points.first == PixelPoint(x: 140, y: 280))
    }

    /// A box burns its pixels in, so every move used to burn the whole screenshot again. Lifted, it shows a stand-in
    /// while it moves and burns in once when the drag ends.
    @Test func movingABoxRendersThePreviewOnlyAtItsEnds() async throws {
        let model = try makeModel()
        await model.chooseRedactScope(.area)
        await model.redact(PixelRect(x: 40, y: 40, width: 200, height: 80))
        #expect(model.selectedRedactionID != nil)
        let count = try await drag(
            "box", model,
            begin: { model.beginReshape() },
            move: { step in
                model.reshapeSelectedRedaction(PixelRect(x: 40 + step * 5, y: 40 + step * 10, width: 200, height: 80))
            },
            end: { await model.finishReshape() })
        #expect(count.lift == 1 && count.moves == 0 && count.land == 1)
        #expect(count.layers == 0, "A box has no layer: the canvas draws its stand-in")
        #expect(model.selectedRedaction?.rect == PixelRect(x: 190, y: 340, width: 200, height: 80))
    }

    /// The layer is the mark as the render draws it: the same pixels where the two overlap, and clear elsewhere.
    @Test func theLayerIsTheMarkAsTheRenderDrawsIt() throws {
        var document = RenderFixture.document(width: 300, height: 600, backdrop: Backdrop(), stripes: true)
        let arrow = Arrow(start: PixelPoint(x: 40, y: 60), end: PixelPoint(x: 250, y: 400), width: 1, tint: .coral)
        document.activeImage.arrows = [arrow]
        let imageID = document.activeImageID
        let layer = try #require(try MarkLayer.render(.arrow(arrow), of: imageID, in: document, maxPixel: 400))
        let composition = Layout.composition(for: document)
        #expect(layer.frame.width > 0 && layer.frame.height > 0)
        #expect(
            CGRect(x: 0, y: 0, width: composition.size.width, height: composition.size.height)
                .insetBy(dx: -0.5, dy: -0.5).contains(layer.frame),
            "The canvas edge cuts the layer, as it cuts the render")
        // The arrow's middle is opaque coral in the layer.
        let placement = try #require(composition.placement(of: imageID))
        let middle = Renderer.canvasPoint(of: arrow.control, at: placement)
        let sx = CGFloat(layer.image.width) / layer.frame.width
        let grid = PixelGrid(layer.image)
        let pixel = grid.pixel(Int((middle.x - layer.frame.minX) * sx), Int((middle.y - layer.frame.minY) * sx))
        #expect(pixel.a > 200, "The arrow is in the layer")
        #expect(grid.pixel(0, 0).a == 0, "Around it the layer is clear")
    }
}
