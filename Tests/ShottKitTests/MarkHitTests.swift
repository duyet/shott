import CoreGraphics
import Foundation
import Testing
@testable import Shott

struct MarkHitTests {
    /// The stroke bends through its middle point. Its Catmull-Rom curve bows away from the raw segments.
    private let bowed = Stroke(
        kind: .pen, points: [PixelPoint(x: 0, y: 0), PixelPoint(x: 50, y: 100), PixelPoint(x: 100, y: 0)],
        width: 0)

    @Test func theBowOfACurvedStrokeIsAHit() {
        // Halfway along the first cubic from (0, 0) to (50, 100).
        let bow = PixelPoint(x: 21.875, y: 56.25)
        #expect(StrokeGeometry.distance(from: bow.cgPoint, to: bowed.points.map(\.cgPoint)) > 5)
        #expect(MarkHit.touches(bowed, at: bow, reach: 0, shortSide: 1000))
    }

    @Test func aPointJustOutsideTheGrownWidthMisses() {
        let stroke = Stroke(points: [PixelPoint(x: 0, y: 100), PixelPoint(x: 200, y: 100)], width: 0)
        let half = StrokeGeometry.lineWidth(.pen, width: 0, shortSide: 1000) / 2
        let edge = half + 10
        #expect(MarkHit.touches(stroke, at: PixelPoint(x: 100, y: 100 + edge - 0.25), reach: 10, shortSide: 1000))
        #expect(!MarkHit.touches(stroke, at: PixelPoint(x: 100, y: 100 + edge + 0.25), reach: 10, shortSide: 1000))
    }

    @Test func anArrowHeadPointOutsideTheShaftIsAHit() {
        let arrow = Arrow(
            start: PixelPoint(x: 20, y: 200), control: PixelPoint(x: 200, y: 200), end: PixelPoint(x: 380, y: 200),
            style: .bold, width: 0)
        let lineWidth = ArrowGeometry.lineWidth(0, shortSide: 400)
        let shaftHalf = lineWidth / 2
        let headHalf = lineWidth * Double(ArrowGeometry.headHalfWidth)
        let point = PixelPoint(x: 380 - 3.4 * lineWidth, y: 200 + shaftHalf + 2)
        #expect(point.y - 200 < headHalf)
        #expect(MarkHit.touches(arrow, at: point, reach: 0, shortSide: 400))
        #expect(!MarkHit.touches(arrow, at: PixelPoint(x: point.x, y: 200 + headHalf + 0.5), reach: 0, shortSide: 400))
    }

    @Test func aNoteUsesItsReachNotTheLineReach() {
        let note = TextNote(string: "Text", center: PixelPoint(x: 200, y: 200))
        let layout = TextNoteLayout(note, shortSide: 400)
        let edge = layout.bounds.maxX
        let inside = PixelPoint(x: Double(edge) + 9.5, y: 200)
        let outside = PixelPoint(x: Double(edge) + 12, y: 200)
        #expect(MarkHit.touches(.note(note), at: inside, reach: 10, shortSide: 400))
        #expect(!MarkHit.touches(.note(note), at: outside, reach: 10, shortSide: 400))
        #expect(MarkHit.touches(.note(note), at: outside, reach: 14, shortSide: 400))
        #expect(EditorModel.noteReach == 10 && EditorModel.lineReach == 14)
        #expect(EditorModel.imageReach(for: .note(note), pixelsPerPoint: 2) == 20)
        #expect(EditorModel.imageReach(for: .stroke(bowed), pixelsPerPoint: 2) == 28)
        #expect(
            EditorModel.imageReach(
                for: .arrow(Arrow(start: PixelPoint(x: 0, y: 0), end: PixelPoint(x: 10, y: 0))), pixelsPerPoint: 2)
                == 28)
    }
}

@MainActor
struct MarkHitEditingTests {
    private func makeModel() throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-mark-hit-\(UUID().uuidString)", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let defaults = try #require(UserDefaults(suiteName: "MarkHitTests.\(UUID().uuidString)"))
        return EditorModel(
            source: SourceImage(RenderFixture.image(width: 400, height: 400)), defaults: defaults, recents: recents)
    }

    private let bowed = Stroke(
        kind: .pen, points: [PixelPoint(x: 0, y: 0), PixelPoint(x: 50, y: 100), PixelPoint(x: 100, y: 0)],
        width: 0)
    private let bow = PixelPoint(x: 21.875, y: 56.25)

    @Test func theEraserTakesTheBowOfACurvedStroke() throws {
        let model = try makeModel()
        model.open(.draw)
        model.apply { $0.activeImage.strokes = [bowed] }
        model.chooseDrawMode(.eraser)
        model.beginErasing()
        model.erase(at: bow, reach: 0)
        model.endGesture()
        #expect(model.document.activeImage.strokes.isEmpty)
    }

    @Test func aHoldOnTheBowFindsTheStroke() throws {
        let model = try makeModel()
        model.apply { $0.activeImage.strokes = [bowed] }
        model.openHoldMenu(atCanvas: bow.cgPoint, reach: 0)
        #expect(model.holdMenu?.mark == bowed.id)
    }

    @Test func theCrossScreenshotPressFindsTheBowAndUsesNoteReach() throws {
        let model = try makeModel()
        model.apply { $0.activeImage.strokes = [bowed] }
        #expect(model.activeMarkTouches(canvasPoint: bow.cgPoint, pixelsPerPoint: 1))

        let note = TextNote(string: "Text", center: PixelPoint(x: 200, y: 200))
        model.apply {
            $0.activeImage.strokes = []
            $0.activeImage.texts = [note]
        }
        let edge = TextNoteLayout(note, shortSide: 400).bounds.maxX
        #expect(model.activeMarkTouches(canvasPoint: CGPoint(x: edge + 9, y: 200), pixelsPerPoint: 1))
        #expect(!model.activeMarkTouches(canvasPoint: CGPoint(x: edge + 12, y: 200), pixelsPerPoint: 1))
    }
}
