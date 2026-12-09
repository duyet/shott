import CoreGraphics
import Foundation
import Testing
@testable import Shott

@MainActor
struct ArrowEditingTests {
    private func makeModel(defaults: UserDefaults? = nil) throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-arrows-\(UUID().uuidString)", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let source = SourceImage(RenderFixture.image(width: 200, height: 400))
        return EditorModel(source: source, defaults: try defaults ?? makeDefaults(), recents: recents)
    }

    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "ArrowEditingTests.\(UUID().uuidString)"))
    }

    /// Draws an arrow the way a drag does: a start, the finger's path, then the end of the drag.
    private func draw(_ model: EditorModel, from start: PixelPoint, to end: PixelPoint) {
        let origin = model.beginArrow(at: start)
        for step in [0.3, 0.7, 1.0] {
            let point = PixelPoint(x: start.x + (end.x - start.x) * step, y: start.y + (end.y - start.y) * step)
            model.setArrow(origin.moving(end: point))
        }
        model.finishArrowGesture()
    }

    /// However far the finger travels, drawing an arrow is one step for Undo.
    @Test func drawingAnArrowIsOneUndoStep() throws {
        let model = try makeModel()
        draw(model, from: PixelPoint(x: 20, y: 300), to: PixelPoint(x: 160, y: 80))
        let arrow = try #require(model.selectedArrow)
        #expect(model.document.activeImage.arrows == [arrow])
        #expect(arrow.end == PixelPoint(x: 160, y: 80))
        #expect(arrow.control == PixelPoint(x: 90, y: 190), "A new arrow is straight")
        #expect(!model.isReshaping, "The bar comes back when the drag ends")

        model.undo()
        #expect(model.document.activeImage.arrows.isEmpty)
        #expect(!model.canUndo)
        model.redo()
        #expect(model.document.activeImage.arrows == [arrow])
    }

    /// A slip of the finger must not leave a speck on the picture or a step in Undo.
    @Test func aDragTooShortToSeeLeavesNothing() throws {
        let model = try makeModel()
        draw(model, from: PixelPoint(x: 50, y: 50), to: PixelPoint(x: 54, y: 53))
        #expect(model.document.activeImage.arrows.isEmpty)
        #expect(model.selectedArrow == nil)
        #expect(!model.canUndo)
    }

    @Test func bendingAnArrowIsOneUndoStep() throws {
        let model = try makeModel()
        draw(model, from: PixelPoint(x: 20, y: 300), to: PixelPoint(x: 160, y: 80))
        let straight = try #require(model.selectedArrow)

        let origin = try #require(model.beginArrowReshape(straight.id))
        #expect(model.isReshaping)
        for y in [200.0, 230, 260] {
            var bent = origin
            bent.control = PixelPoint(x: 120, y: y)
            model.setArrow(bent)
        }
        model.finishArrowGesture()
        #expect(model.selectedArrow?.control == PixelPoint(x: 120, y: 260))

        model.undo()
        #expect(model.document.activeImage.arrows == [straight])
    }

    /// The last look is the next arrow's look, in this editor and the next one.
    @Test func theLastChoicesAreRemembered() throws {
        let defaults = try makeDefaults()
        let first = try makeModel(defaults: defaults)
        #expect(first.activeArrow.style == .bold && first.activeArrow.tint == .coral)
        #expect(first.activeArrow.width == Arrow.defaultWidth)
        first.chooseArrowStyle(.double)
        first.chooseArrowTint(.blue)
        first.chooseArrowWidth(0.8)

        let second = try makeModel(defaults: defaults)
        draw(second, from: PixelPoint(x: 20, y: 300), to: PixelPoint(x: 160, y: 80))
        let arrow = try #require(second.selectedArrow)
        #expect(arrow.style == .double && arrow.tint == .blue && arrow.width == 0.8)

        EditorModel.resetChoices(in: defaults)
        let third = try makeModel(defaults: defaults)
        #expect(third.activeArrow.style == .bold && third.activeArrow.tint == .coral)
        #expect(third.activeArrow.width == Arrow.defaultWidth)
    }

    /// #37: the edge color is one more choice: it changes the picked arrow as one undo step, the next arrow takes it,
    /// the next editor remembers it, Auto goes back to the contrasting edge, and Reset editor choices forgets it.
    @Test func theEdgeIsAChoiceLikeTheColor() throws {
        let defaults = try makeDefaults()
        let model = try makeModel(defaults: defaults)
        #expect(model.activeArrowEdge == nil, "New arrows start with the automatic edge")
        draw(model, from: PixelPoint(x: 20, y: 300), to: PixelPoint(x: 160, y: 80))
        model.chooseArrowEdge(.ink)
        #expect(model.selectedArrow?.edge == .ink)
        model.undo()
        #expect(model.selectedArrow?.edge == nil, "One undo takes the edge back")
        #expect(model.document.activeImage.arrows.count == 1, "and leaves the arrow")
        model.redo()
        #expect(model.selectedArrow?.edge == .ink)

        let next = try makeModel(defaults: defaults)
        draw(next, from: PixelPoint(x: 20, y: 300), to: PixelPoint(x: 160, y: 80))
        #expect(next.selectedArrow?.edge == .ink, "The last edge is the next arrow's edge")
        next.chooseArrowEdge(nil)
        #expect(next.selectedArrow?.edge == nil)
        #expect(try makeModel(defaults: defaults).activeArrowEdge == nil, "Auto is remembered too")

        next.chooseArrowEdge(.custom(rgb: 0x2CF55E))
        EditorModel.resetChoices(in: defaults)
        #expect(try makeModel(defaults: defaults).activeArrowEdge == nil)
    }

    @Test func aChoiceRestylesThePickedArrowAsOneStep() throws {
        let model = try makeModel()
        draw(model, from: PixelPoint(x: 20, y: 300), to: PixelPoint(x: 160, y: 80))
        model.chooseArrowStyle(.outline)
        model.chooseArrowTint(.ink)
        #expect(model.selectedArrow?.style == .outline)
        #expect(model.selectedArrow?.tint == .ink)
        model.undo()
        #expect(model.selectedArrow?.tint == .coral)
        #expect(model.selectedArrow?.style == .outline)
    }

    /// One thing is picked at a time, so one bar shows at a time.
    @Test func pickingABoxLetsGoOfTheArrowAndBack() async throws {
        let model = try makeModel()
        draw(model, from: PixelPoint(x: 20, y: 300), to: PixelPoint(x: 160, y: 80))
        let arrow = try #require(model.selectedArrow)

        await model.chooseRedactScope(.area)
        await model.redact(PixelRect(x: 10, y: 10, width: 60, height: 40))
        #expect(model.selectedRedaction != nil)
        #expect(model.selectedArrow == nil)

        model.selectArrow(arrow.id)
        #expect(model.selectedRedaction == nil)
        #expect(model.selectedArrow == arrow)

        model.selectRedaction(at: CGPoint(x: 190, y: 390))
        #expect(model.selectedArrow == nil, "A tap on the bare image lets go of the arrow")
    }

    @Test func thePickedArrowStaysPickedWhenTheArrowToolCloses() throws {
        let model = try makeModel()
        model.open(.arrow)
        #expect(model.isSelecting, "The Arrow tool takes drags on the image")
        model.addArrow()
        let arrow = try #require(model.selectedArrow)
        #expect(arrow.length > ArrowGeometry.minimumLength)
        model.panel = nil
        #expect(model.selectedArrow == arrow, "Its bar is there when the panel closes")
        model.open(.crop)
        #expect(model.selectedArrow == nil)
    }

    /// An arrow added exactly over another hides it, so the user would see one arrow where there are two. Each add
    /// steps down and to the right by the same visible amount, and stays inside the picture.
    @Test func eachAddedArrowSitsOffsetFromThePreviousOne() throws {
        let model = try makeModel()
        model.addArrow()
        model.addArrow()
        model.addArrow()
        let arrows = model.document.activeImage.arrows
        #expect(arrows.count == 3)
        #expect(Set(arrows.map { [$0.start, $0.control, $0.end] }).count == 3, "No two arrows share their points")

        let step = 0.04 * 200  // 4% of the picture's short side
        for (previous, next) in zip(arrows, arrows.dropFirst()) {
            let pairs = [(previous.start, next.start), (previous.control, next.control), (previous.end, next.end)]
            for (before, after) in pairs {
                #expect(abs(after.x - before.x - step) < 0.001, "Down and to the right by one step")
                #expect(abs(after.y - before.y - step) < 0.001)
            }
        }
        let crop = Layout.effectiveCrop(model.document.activeImage).cgRect
        for arrow in arrows {
            #expect(crop.contains(arrow.start.cgPoint) && crop.contains(arrow.end.cgPoint))
        }
    }

    /// The offset exists to tell arrows apart, so it applies only to an arrow that would cover another exactly.
    @Test func anArrowThatCoversNothingKeepsTheDefaultPlace() throws {
        let model = try makeModel()
        model.addArrow()
        let first = try #require(model.selectedArrow)
        model.undo()
        draw(model, from: PixelPoint(x: 20, y: 300), to: PixelPoint(x: 160, y: 80))
        model.addArrow()
        let added = try #require(model.selectedArrow)
        #expect(added.start == first.start && added.end == first.end)
        #expect(model.document.activeImage.arrows.count == 2)
    }

    /// Once another step would leave the picture the arrows stop moving, so every arrow stays whole inside it and
    /// adding never fails, however many are added.
    @Test func addedArrowsNeverLeaveThePicture() throws {
        let model = try makeModel()
        for _ in 0..<40 { model.addArrow() }
        #expect(model.document.activeImage.arrows.count == 40)
        let crop = Layout.effectiveCrop(model.document.activeImage).cgRect
        for arrow in model.document.activeImage.arrows {
            #expect(crop.contains(arrow.start.cgPoint) && crop.contains(arrow.end.cgPoint))
        }
    }

    /// Offsetting an added arrow is part of the add, so Undo takes back the arrow and nothing else.
    @Test func addingAnOffsetArrowIsOneUndoStep() throws {
        let model = try makeModel()
        model.addArrow()
        let first = model.document.activeImage.arrows
        model.addArrow()
        #expect(model.document.activeImage.arrows.count == 2)
        model.undo()
        #expect(model.document.activeImage.arrows == first)
    }

    @Test func deletingThePickedArrowIsOneUndoStep() throws {
        let model = try makeModel()
        model.addArrow()
        #expect(model.document.activeImage.arrows.count == 1)
        model.deleteSelectedArrow()
        #expect(model.document.activeImage.arrows.isEmpty && model.selectedArrow == nil)
        model.undo()
        #expect(model.document.activeImage.arrows.count == 1)
    }

    /// A second finger turns the drag into a pinch. The arrow that was being drawn goes, with no step left behind.
    @Test func aCancelledDrawLeavesNothing() throws {
        let model = try makeModel()
        let origin = model.beginArrow(at: PixelPoint(x: 20, y: 20))
        model.setArrow(origin.moving(end: PixelPoint(x: 150, y: 300)))
        model.cancelArrowDrawing()
        #expect(model.document.activeImage.arrows.isEmpty)
        #expect(!model.canUndo && !model.isReshaping)
    }

    @Test func arrowsTurnWithThePicture() throws {
        let model = try makeModel()
        draw(model, from: PixelPoint(x: 20, y: 300), to: PixelPoint(x: 160, y: 80))
        model.rotateClockwise()
        let turned = try #require(model.selectedArrow)
        #expect(turned.start == PixelPoint(x: 100, y: 20))
        #expect(turned.end == PixelPoint(x: 320, y: 160))
    }

    /// What Copy exports has the arrow on it.
    @Test func theExportHasTheArrow() async throws {
        let model = try makeModel()
        model.chooseArrowStyle(.line)
        model.chooseArrowTint(.blue)
        model.chooseArrowWidth(1)
        draw(model, from: PixelPoint(x: 20, y: 100), to: PixelPoint(x: 180, y: 100))
        let png = try await model.exportPNG()
        let provider = try #require(CGDataProvider(data: png as CFData))
        let image = try #require(
            CGImage(pngDataProviderSource: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let pixel = PixelGrid(image).pixel(60, 100)
        #expect(abs(pixel.r - 0x3B) <= 2 && abs(pixel.g - 0x82) <= 2 && abs(pixel.b - 0xF6) <= 2)
    }
}
