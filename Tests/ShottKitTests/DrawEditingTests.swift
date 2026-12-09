import CoreGraphics
import Foundation
import Testing
@testable import Shott

@MainActor
struct DrawEditingTests {
    private func makeModel(defaults: UserDefaults? = nil) throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-draw-\(UUID().uuidString)", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let source = SourceImage(RenderFixture.image(width: 200, height: 400))
        return EditorModel(source: source, defaults: try defaults ?? makeDefaults(), recents: recents)
    }

    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "DrawEditingTests.\(UUID().uuidString)"))
    }

    /// A finger's path: many points along a line from `start` to `end`.
    private func path(from start: PixelPoint, to end: PixelPoint, count: Int = 60) -> [PixelPoint] {
        (0...count).map { index in
            let t = Double(index) / Double(count)
            return PixelPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t)
        }
    }

    @Test func drawOpensOnThePen() throws {
        let model = try makeModel()
        model.open(.draw)
        #expect(model.drawMode == .pen)
        #expect(model.isSelecting, "The Draw tool takes drags on the image")
    }

    /// However long the line, it is one step for Undo, and it keeps only the points its shape needs.
    @Test func aDrawnLineIsOneUndoStepWithTheCurrentLook() throws {
        let model = try makeModel()
        model.open(.draw)
        model.chooseStrokeTint(.blue)
        model.addStroke(path(from: PixelPoint(x: 20, y: 40), to: PixelPoint(x: 180, y: 300)))
        let stroke = try #require(model.document.activeImage.strokes.first)
        #expect(stroke.kind == .pen && stroke.tint == .blue)
        #expect(stroke.points.count == 2, "A straight line keeps its ends only")
        #expect(model.selectedStroke == nil, "Drawing leaves nothing picked, so the next line can follow")
        model.undo()
        #expect(model.document.activeImage.strokes.isEmpty)
        #expect(!model.canUndo)
    }

    @Test func theMarkerDrawsMarkerLinesInItsOwnColor() throws {
        let model = try makeModel()
        model.open(.draw)
        model.chooseDrawMode(.marker)
        model.addStroke(path(from: PixelPoint(x: 20, y: 40), to: PixelPoint(x: 180, y: 40)))
        let stroke = try #require(model.document.activeImage.strokes.first)
        #expect(stroke.kind == .marker)
        #expect(stroke.tint == RedactTint.strokePresets(.marker)[0], "A marker starts in highlighter yellow")
    }

    /// The eraser takes away the lines and arrows it touches, and nothing else, as one undo step per drag.
    @Test func theEraserTakesAwayOnlyWhatItTouches() throws {
        let model = try makeModel()
        model.open(.draw)
        model.addStroke(path(from: PixelPoint(x: 20, y: 50), to: PixelPoint(x: 180, y: 50)))
        model.addStroke(path(from: PixelPoint(x: 20, y: 200), to: PixelPoint(x: 180, y: 200)))
        model.apply {
            $0.activeImage.arrows = [Arrow(start: PixelPoint(x: 20, y: 350), end: PixelPoint(x: 180, y: 350))]
        }
        let kept = model.document.activeImage.strokes[1]

        model.chooseDrawMode(.eraser)
        model.beginErasing()
        model.erase(at: PixelPoint(x: 100, y: 120), reach: 6)
        #expect(model.document.activeImage.strokes.count == 2, "Far from every line, nothing goes")
        model.erase(at: PixelPoint(x: 100, y: 52), reach: 6)
        model.erase(at: PixelPoint(x: 100, y: 349), reach: 6)
        model.endGesture()
        #expect(model.document.activeImage.strokes == [kept])
        #expect(model.document.activeImage.arrows.isEmpty)

        model.undo()
        #expect(
            model.document.activeImage.strokes.count == 2 && model.document.activeImage.arrows.count == 1,
            "One Undo brings both back")
    }

    @Test func anEraserDragThatTouchesNothingLeavesNoStep() throws {
        let model = try makeModel()
        model.open(.draw)
        model.chooseDrawMode(.eraser)
        model.beginErasing()
        model.erase(at: PixelPoint(x: 100, y: 120), reach: 6)
        model.endGesture()
        #expect(!model.canUndo)
    }

    /// A tap on a line picks it, and Draw switches to that line's kind so its controls are the line's. A tap on the
    /// bare image lets go, and a tap with nothing picked leaves a dot.
    @Test func aTapPicksALineLetsGoOrLeavesADot() throws {
        let model = try makeModel()
        model.open(.draw)
        model.chooseDrawMode(.marker)
        model.addStroke(path(from: PixelPoint(x: 20, y: 50), to: PixelPoint(x: 180, y: 50)))
        let line = try #require(model.document.activeImage.strokes.first)
        model.chooseDrawMode(.pen)

        model.tapInDraw(at: PixelPoint(x: 90, y: 54), reach: 6)
        #expect(model.selectedStroke == line)
        #expect(model.drawMode == .marker)

        model.tapInDraw(at: PixelPoint(x: 90, y: 250), reach: 6)
        #expect(model.selectedStroke == nil)
        #expect(model.document.activeImage.strokes.count == 1, "The tap that lets go draws nothing")

        model.tapInDraw(at: PixelPoint(x: 90, y: 250), reach: 6)
        #expect(model.document.activeImage.strokes.count == 2)
        #expect(model.document.activeImage.strokes.last?.points == [PixelPoint(x: 90, y: 250)])
    }

    /// Draw has no arrow controls, so a tap on an arrow in Draw opens the Arrow tool on it, with the arrow picked,
    /// even when a line was picked before.
    @Test func aTapOnAnArrowInDrawOpensTheArrowToolOnIt() throws {
        let model = try makeModel()
        model.open(.draw)
        model.addStroke(path(from: PixelPoint(x: 20, y: 50), to: PixelPoint(x: 180, y: 50)))
        model.apply {
            $0.activeImage.arrows = [Arrow(start: PixelPoint(x: 20, y: 350), end: PixelPoint(x: 180, y: 350))]
        }
        model.tapInDraw(at: PixelPoint(x: 90, y: 54), reach: 6)
        #expect(model.selectedStroke != nil)
        model.tapInDraw(at: PixelPoint(x: 100, y: 352), reach: 6)
        #expect(model.panel == .arrow)
        #expect(model.selectedArrow == model.document.activeImage.arrows.first)
        #expect(model.drawMode == .pen, "Draw keeps its own mode")
    }

    /// A move is one undo step however far the finger goes, and the line keeps its shape.
    @Test func movingALineIsOneUndoStep() throws {
        let model = try makeModel()
        model.open(.draw)
        model.addStroke([PixelPoint(x: 20, y: 50), PixelPoint(x: 100, y: 90), PixelPoint(x: 180, y: 50)])
        model.panel = nil
        let line = try #require(model.document.activeImage.strokes.first)
        let origin = try #require(model.beginStrokeMove(line.id))
        for step in [10.0, 25, 40] {
            model.setStroke(origin.moved(by: CGSize(width: step, height: step / 2)))
        }
        model.endGesture()
        #expect(model.document.activeImage.strokes.first?.points.first == PixelPoint(x: 60, y: 70))
        #expect(model.selectedStroke?.id == line.id, "The moved line stays picked, with its bar")
        model.undo()
        #expect(model.document.activeImage.strokes.first == line)
    }

    @Test func aColorOrWidthChangesThePickedLineAndThenDelete() throws {
        let model = try makeModel()
        model.open(.draw)
        model.addStroke(path(from: PixelPoint(x: 20, y: 50), to: PixelPoint(x: 180, y: 50)))
        let line = try #require(model.document.activeImage.strokes.first)
        model.selectStroke(line.id)
        model.chooseStrokeTint(.ink)
        model.chooseStrokeWidth(0.9)
        #expect(model.selectedStroke?.tint == .ink)
        #expect(model.selectedStroke?.width == 0.9)
        model.deleteSelectedStroke()
        #expect(model.document.activeImage.strokes.isEmpty && model.selectedStroke == nil)
    }

    /// Switching the mode lets go of a pick, since the new mode's controls are not for it.
    @Test func switchingTheModeLetsGoOfThePick() throws {
        let model = try makeModel()
        model.open(.draw)
        model.addArrow()
        #expect(model.selectedArrow != nil)
        model.chooseDrawMode(.pen)
        #expect(model.selectedArrow == nil)
    }

    /// The mode and each kind's color and width are remembered for the next editor, and Reset editor choices puts
    /// them back.
    @Test func drawChoicesAreRememberedAndReset() throws {
        let defaults = try makeDefaults()
        let model = try makeModel(defaults: defaults)
        model.chooseDrawMode(.marker)
        model.chooseStrokeTint(.custom(rgb: 0x7EE0A1))
        model.chooseStrokeWidth(0.8)
        model.chooseDrawMode(.pen)
        model.chooseStrokeTint(.blue)
        model.chooseDrawMode(.marker)

        let next = try makeModel(defaults: defaults)
        #expect(next.drawMode == .marker)
        #expect(next.strokeTints[.marker] == .custom(rgb: 0x7EE0A1))
        #expect(next.strokeWidths[.marker] == 0.8)
        #expect(next.strokeTints[.pen] == .blue)

        EditorModel.resetChoices(in: defaults)
        let reset = try makeModel(defaults: defaults)
        #expect(reset.drawMode == .pen)
        #expect(reset.strokeTints[.pen] == RedactTint.strokePresets(.pen)[0])
        #expect(reset.strokeTints[.marker] == RedactTint.strokePresets(.marker)[0])
        #expect(reset.strokeWidths[.marker] == Stroke.defaultWidth)
    }

    /// The usage event names the tool by what the bar calls it, so Draw counts as "draw" and Arrow as "arrow".
    @Test func openingDrawIsReportedAsDraw() {
        #expect(AnalyticsEvent.toolOpened(.draw).properties == ["tool": "draw"])
        #expect(AnalyticsEvent.toolOpened(.arrow).properties == ["tool": "arrow"])
    }

    /// A quarter turn carries the lines with the picture.
    @Test func aTurnCarriesTheLines() throws {
        let model = try makeModel()
        model.open(.draw)
        model.addStroke([PixelPoint(x: 10, y: 20), PixelPoint(x: 60, y: 150)])
        model.rotateClockwise()
        #expect(
            model.document.activeImage.strokes.first?.points == [PixelPoint(x: 380, y: 10), PixelPoint(x: 250, y: 60)])
    }
}
