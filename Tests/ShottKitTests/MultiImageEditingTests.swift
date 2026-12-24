import CoreGraphics
import Foundation
import Testing
@testable import Shott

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

    @Test func aHoldOnThePictureShowsItsHandlesWhileAToolStaysOpen() throws {
        let images = [shot(100, 200), shot(100, 200)]
        let model = try makeModel(images)
        model.toggleInDock(.draw)
        let card = try #require(Layout.composition(for: model.document).placement(of: images[0].id)).cardRect
        model.openHoldMenu(atCanvas: CGPoint(x: card.midX, y: card.midY))
        #expect(model.panel == .draw && model.handlesWhileTool)
        #expect(model.holdMenu != nil)
        model.unfocusImage()
        #expect(!model.handlesWhileTool)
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

    @Test func aTurnTurnsTheActiveScreenshotOnly() throws {
        let images = [shot(100, 200), shot(60, 120)]
        let model = try makeModel(images)
        model.activateImage(images[1].id)
        model.rotateClockwise()
        #expect(model.document.images[0].quarters == 0)
        #expect(model.document.images[1].quarters == 1)
        #expect(model.document.images[1].orientedSize == PixelSize(width: 120, height: 60))
    }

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

    @Test func addingScreenshotsIsOneStepAndStopsAtSix() async throws {
        let model = try makeModel([shot(100, 200)])
        let sources = (0..<7).map { _ in SourceImage(Fixtures.solid(width: 50, height: 100, (200, 200, 200))) }
        await model.addImages(sources)
        #expect(model.document.images.count == ShotDocument.maxImages)
        #expect(model.document.activeImageID == model.document.images.last?.id, "The last one added is active")
        #expect(!model.canAddImages)
        model.undo()
        #expect(model.document.images.count == 1, "One Undo takes back the whole pick")
    }

    @Test func deletingKeepsTheLastAndPicksANeighbor() throws {
        let images = [shot(100, 200), shot(100, 200), shot(100, 200)]
        let model = try makeModel(images)
        model.activateImage(images[1].id)
        model.removeImage(images[1].id)
        #expect(model.document.images.map(\.id) == [images[0].id, images[2].id])
        #expect(model.document.activeImageID == images[2].id)
        model.removeImage(images[0].id)
        model.removeImage(images[2].id)
        #expect(model.document.images.map(\.id) == [images[2].id], "An edit keeps one screenshot")
    }

    @Test func movingChangesTheOrderTheyAreDrawnIn() throws {
        let images = [shot(100, 200), shot(100, 200), shot(100, 200)]
        let model = try makeModel(images)
        model.moveImage(images[2].id, to: 0)
        #expect(model.document.images.map(\.id) == [images[2].id, images[0].id, images[1].id])
        model.undo()
        #expect(model.document.images.map(\.id) == images.map(\.id))
    }

    @Test func aDuplicateKeepsItsMarksUnderANewID() async throws {
        var first = shot(100, 200)
        first.arrows = [Arrow(start: PixelPoint(x: 1, y: 1), end: PixelPoint(x: 50, y: 50))]
        let model = try makeModel([first, shot(100, 200)])
        await model.duplicateImage(first.id)
        let copy = model.document.images[1]
        let copied = try #require(copy.arrows.first)
        let original = try #require(first.arrows.first)
        #expect(copy.id != first.id)
        #expect(copied.id != original.id, "The copy is not the same arrow")
        #expect(copied.start == original.start && copied.end == original.end)
        #expect(copy.source === first.source, "The pixels are shared, never copied")
        #expect(model.document.activeImageID == copy.id)
    }

    @Test func aReplacementStartsBareInThePlaceOfTheOld() async throws {
        var first = shot(100, 200)
        first.redactions = [Redaction(rect: PixelRect(x: 1, y: 1, width: 10, height: 10), style: .solid)]
        let model = try makeModel([first, shot(100, 200)])
        let source = SourceImage(Fixtures.solid(width: 80, height: 80, (10, 10, 10)))
        await model.replaceImage(first.id, with: source)
        let replaced = model.document.images[0]
        #expect(replaced.source === source)
        #expect(replaced.id != first.id, "A new id, so Recent stores the new pixels")
        #expect(replaced.redactions.isEmpty)
    }

    private func textShot(_ lines: [String]) -> ShotImage {
        ShotImage(source: SourceImage(Fixtures.text(lines, width: 1100, height: 320, fontSize: 64)))
    }

    /// Vision answers after a touch on another card: the box still goes on the screenshot it was drawn on.
    @Test func aBoxStaysOnTheScreenshotItWasDrawnOnWhenAnotherIsPickedMeanwhile() async throws {
        let images = [textShot(["Hello Shott 123"]), shot(1100, 320)]
        let model = try makeModel(images)
        let drawn = Task { await model.redact(PixelRect(x: 0, y: 0, width: 1100, height: 320)) }
        for _ in 0..<100_000 where model.pendingSelection == nil { await Task.yield() }
        #expect(model.pendingSelection != nil, "Vision is reading")
        model.activateImage(images[1].id)
        await drawn.value
        #expect(model.document.images[0].redactions.count == 1)
        #expect(model.document.images[1].redactions.isEmpty)
        #expect(model.selectedRedactionID == nil, "The pick belongs to a screenshot that is no longer active")
    }

    @Test func settleWaitsForEveryScreenshotsLook() async throws {
        let lines = ["Mail jane@example.com"]
        let images = [textShot(lines), textShot(lines), textShot(lines)]
        let model = try makeModel(images)
        let looking = Task { await model.hidePrivateDetails(inEach: images.map(\.id)) }
        for _ in 0..<100_000 where !model.isScanning { await Task.yield() }
        #expect(model.isScanning)
        await model.settle()
        #expect(model.document.images.map(\.redactions.count) == [1, 1, 1], "Nothing is left unlooked at")
        #expect(await looking.value == 3)
    }

    @Test func aHoldResolvesToTheScreenshotUnderTheCanvasPoint() {
        let doc = ShotDocument(
            images: [shot(100, 200), shot(100, 200)], backdrop: Backdrop(), arrangement: Arrangement(gap: 0.3))
        let composition = Layout.composition(for: doc)
        let second = composition.placements[1]
        let canvasPoint = second.canvasPoint(of: CGPoint(x: 30, y: 50))
        for active in doc.images.map(\.id) {
            let target = EditorModel.holdTarget(at: canvasPoint, in: composition, active: active)
            #expect(target?.imageID == second.imageID)
            #expect(abs((target?.point.x ?? 0) - 30) < 0.001 && abs((target?.point.y ?? 0) - 50) < 0.001)
        }
        let corner = CGPoint(x: -50, y: -50)
        let off = EditorModel.holdTarget(at: corner, in: composition, active: doc.images[0].id)
        #expect(off?.imageID == doc.images[0].id, "Off every card, the active screenshot reads it")
    }

    @Test func thePreviewKeepsTheDocumentItWasRenderedFrom() async throws {
        let model = try makeModel([shot(100, 200), shot(100, 200)])
        #expect(await previewCatchesUp(model), "The first render never finished")
        let row = model.document
        model.apply { $0.arrangement.style = .column }
        #expect(model.previewDocument == row, "Until the column renders, the picture on screen is the row")
        #expect(await previewCatchesUp(model), "The column never rendered")
        let shown = try #require(model.previewDocument)
        let preview = try #require(model.preview)
        let size = Renderer.outputSize(canvas: Layout.composition(for: shown).size, maxPixel: 400)
        #expect(preview.width == size.width && preview.height == size.height, "The preview has its document's shape")
    }

    private func previewCatchesUp(_ model: EditorModel) async -> Bool {
        for _ in 0..<200 {
            if model.previewDocument == model.document { return true }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return false
    }

    @Test func aSaveRemovesThePixelsOfADeletedScreenshot() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-multi-save-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = RecentStore(directory: directory)
        let images = [shot(100, 200), shot(100, 200)]
        var doc = ShotDocument(images: images)
        let saved = try await store.save(doc, id: nil)
        doc.remove(images[0].id)
        try await store.save(doc, id: saved.id)
        let files = try FileManager.default.contentsOfDirectory(
            atPath: directory.appending(path: saved.id.uuidString).path)
        #expect(files.filter { $0.hasPrefix("source") } == ["source-\(images[1].id.uuidString).png"])
        #expect(try await store.load(saved.id).images.map(\.id) == [images[1].id])
    }

    @Test func aScreenshotGoesToTheFrontAndTheBack() {
        var doc = ShotDocument(images: [shot(100, 200), shot(100, 200), shot(100, 200)])
        let ids = doc.images.map(\.id)
        #expect(doc.canBringToFront(image: ids[0]) && !doc.canSendToBack(image: ids[0]))
        #expect(!doc.canBringToFront(image: ids[2]) && doc.canSendToBack(image: ids[2]))
        #expect(!doc.canBringToFront(image: UUID()) && !doc.canSendToBack(image: UUID()))
        doc.bringToFront(image: ids[0])
        #expect(doc.images.map(\.id) == [ids[1], ids[2], ids[0]])
        doc.sendToBack(image: ids[0])
        #expect(doc.images.map(\.id) == ids)
    }

    @Test func aTapOutsideLetsTheImageRingGoAndATapTakesItBack() throws {
        let images = [shot(100, 200), shot(100, 200)]
        let model = try makeModel(images)
        #expect(model.isImageFocused)
        model.unfocusImage()
        #expect(!model.isImageFocused)
        model.activateImage(images[0].id)
        #expect(model.isImageFocused, "A tap on the active screenshot takes its ring and handles again")
        model.unfocusImage()
        model.activateImage(UUID())
        #expect(!model.isImageFocused, "An id the edit does not hold changes nothing")
        model.activateImage(images[1].id)
        #expect(model.isImageFocused, "Another screenshot is focused")
    }

    @Test func aHoldOnABareScreenshotOffersItsOrder() async throws {
        let images = [shot(100, 200), shot(100, 200), shot(100, 200)]
        let model = try makeModel(images)
        func hold(_ id: UUID) throws -> EditorModel.HoldMenu {
            let placement = try #require(Layout.composition(for: model.document).placement(of: id))
            model.openHoldMenu(
                atCanvas: CGPoint(x: placement.cardRect.midX, y: placement.cardRect.midY), reach: 0)
            return try #require(model.holdMenu)
        }

        var menu = try hold(images[0].id)
        #expect(menu.mark == nil && menu.image == images[0].id)
        #expect(menu.items.first == .bringImageToFront)
        #expect(!menu.items.contains(.sendImageToBack), "It is at the back already")
        await model.chooseFromHoldMenu(.bringImageToFront)
        #expect(model.document.images.last?.id == images[0].id)
        #expect(model.document.activeImageID == images[0].id, "Ordering keeps the active screenshot")

        menu = try hold(images[0].id)
        #expect(menu.items.first == .sendImageToBack)
        #expect(!menu.items.contains(.bringImageToFront), "It is on top now")
        await model.chooseFromHoldMenu(.sendImageToBack)
        #expect(model.document.images.first?.id == images[0].id)

        model.undo()
        #expect(model.document.images.last?.id == images[0].id, "One undo puts it back on top")
    }
}
