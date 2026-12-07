import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// The editor with several screenshots: the tools act on the active one only.
@MainActor
struct MultiImageEditingTests {
    private func shot(_ width: Int, _ height: Int) -> ShotImage {
        ShotImage(source: SourceImage(Fixtures.solid(width: width, height: height, (40, 90, 200))))
    }

    private func makeModel(_ images: [ShotImage], backdrop: Backdrop? = Backdrop()) throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-multi-editor-\(UUID().uuidString)", directoryHint: .isDirectory)
        let defaults = try #require(UserDefaults(suiteName: "MultiImageEditingTests.\(UUID().uuidString)"))
        return EditorModel(
            document: ShotDocument(images: images, backdrop: backdrop), recentID: UUID(), defaults: defaults,
            previewMaxPixel: 400,
            recents: RecentStore(
                directory: root.appending(path: "Recents"),
                photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops"))))
    }

    @Test func anArrowGoesOnTheActiveScreenshotOnly() throws {
        let images = [shot(100, 200), shot(100, 200)]
        let model = try makeModel(images)
        #expect(model.document.activeImageID == images[0].id, "The first screenshot starts active")
        model.activateImage(images[1].id)
        model.addArrow()
        #expect(model.document.images[0].arrows.isEmpty)
        #expect(model.document.images[1].arrows.count == 1)
    }

    /// Picking another screenshot is not an edit: it lets go of the pick and adds no undo step.
    @Test func activatingLetsGoOfThePickAndAddsNoUndoStep() throws {
        let images = [shot(100, 200), shot(100, 200)]
        let model = try makeModel(images)
        model.addArrow()
        #expect(model.selectedArrowID != nil)
        let steps = model.canUndo
        model.activateImage(images[1].id)
        #expect(model.selectedArrowID == nil)
        #expect(model.document.activeImageID == images[1].id)
        model.undo()
        #expect(model.document.images[0].arrows.isEmpty, "Undo takes back the arrow, not the switch")
        #expect(steps)
    }

    @Test func anUnknownScreenshotChangesNothing() throws {
        let images = [shot(100, 200), shot(100, 200)]
        let model = try makeModel(images)
        model.activateImage(UUID())
        #expect(model.document.activeImageID == images[0].id)
    }

    /// A turn turns the active screenshot and leaves the others as they were.
    @Test func aTurnTurnsTheActiveScreenshotOnly() throws {
        let images = [shot(100, 200), shot(60, 120)]
        let model = try makeModel(images)
        model.activateImage(images[1].id)
        model.rotateClockwise()
        #expect(model.document.images[0].quarters == 0)
        #expect(model.document.images[1].quarters == 1)
        #expect(model.document.images[1].orientedSize == PixelSize(width: 120, height: 60))
    }

    /// A drag on the backdrop moves the whole group: the screenshots keep their places relative to each other.
    @Test func theGroupMovesAsOne() {
        var doc = ShotDocument(
            images: [shot(100, 100), shot(100, 100)], backdrop: Backdrop(padding: 1, aspect: .square),
            arrangement: Arrangement(gap: 0))
        let before = Layout.composition(for: doc)
        doc.backdrop?.offsetY = 1
        let after = Layout.composition(for: doc)
        let dy = after.placements[0].cardRect.minY - before.placements[0].cardRect.minY
        #expect(dy > 0)
        #expect(after.placements[1].cardRect.minY - before.placements[1].cardRect.minY == dy)
        #expect(after.placements[1].cardRect.minX - after.placements[0].cardRect.minX == 100)
    }

    /// A hold maps through the screenshot under the finger: a canvas point and its image point map to each other.
    @Test func pointsMapBetweenTheCanvasAndEachScreenshot() {
        var second = shot(200, 400)
        second.crop = PixelRect(x: 20, y: 40, width: 100, height: 200)
        let doc = ShotDocument(
            images: [shot(100, 200), second], backdrop: Backdrop(), arrangement: Arrangement(style: .cascade))
        let composition = Layout.composition(for: doc)
        for placement in composition.placements {
            let point = CGPoint(x: Double(placement.crop.x) + 30, y: Double(placement.crop.y) + 50)
            let back = placement.imagePoint(of: placement.canvasPoint(of: point))
            #expect(abs(back.x - point.x) < 0.001 && abs(back.y - point.y) < 0.001)
        }
        let onSecond = composition.placements[1].canvasPoint(of: CGPoint(x: 100, y: 200))
        #expect(composition.placement(at: onSecond)?.imageID == second.id, "Later screenshots are on top")
    }
}
