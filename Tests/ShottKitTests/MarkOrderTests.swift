import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// TestFlight report #50: a hold on a line, an arrow or a note brings it to the front or sends it to the back, across
/// kinds, so an arrow can lie over a note (docs/design/canvas-marks.md, "Order").
@MainActor
struct MarkOrderTests {
    private let pen = Stroke(kind: .pen, points: [PixelPoint(x: 20, y: 20), PixelPoint(x: 180, y: 20)])
    private let marker = Stroke(kind: .marker, points: [PixelPoint(x: 20, y: 30), PixelPoint(x: 180, y: 30)])
    private let secondPen = Stroke(kind: .pen, points: [PixelPoint(x: 20, y: 40), PixelPoint(x: 180, y: 40)])
    /// A white line across the middle of a 400 pixel shot, under the blue note there.
    private let arrow = Arrow(
        start: PixelPoint(x: 20, y: 200), end: PixelPoint(x: 380, y: 200), style: .line, width: 1, tint: .white)
    private let note = TextNote(
        string: "Look", center: PixelPoint(x: 200, y: 200), size: 0.6, style: .label, tint: .blue)

    private func image() -> ShotImage {
        var image = ShotImage(source: SourceImage(RenderFixture.image(width: 400, height: 400)))
        image.strokes = [pen, marker, secondPen]
        image.arrows = [arrow]
        image.texts = [note]
        return image
    }

    // MARK: The order

    @Test func withNoOrderMarkersPensArrowsThenNotesStackAsBefore() {
        #expect(image().markOrder.isEmpty)
        #expect(
            image().marks.map(\.id) == [marker.id, pen.id, secondPen.id, arrow.id, note.id],
            "Markers under pens, so a highlight never dims ink, then arrows, then notes")
    }

    @Test func bringToFrontAndSendToBackMoveOneMarkAcrossKinds() {
        var image = self.image()
        #expect(image.canBringToFront(arrow.id) && image.canSendToBack(arrow.id))
        #expect(!image.canBringToFront(note.id), "The note is on top already")
        #expect(!image.canSendToBack(marker.id), "The marker is at the bottom already")
        #expect(!image.canBringToFront(UUID()) && !image.canSendToBack(UUID()), "An id that is no mark here")

        image.bringToFront(arrow.id)
        #expect(image.marks.map(\.id) == [marker.id, pen.id, secondPen.id, note.id, arrow.id])
        image.sendToBack(note.id)
        #expect(image.marks.map(\.id) == [note.id, marker.id, pen.id, secondPen.id, arrow.id])
        #expect(!image.canSendToBack(note.id) && !image.canBringToFront(arrow.id))
    }

    @Test func aLoneMarkCanGoNowhere() {
        var image = ShotImage(source: SourceImage(RenderFixture.image(width: 100, height: 100)))
        image.arrows = [arrow]
        #expect(!image.canBringToFront(arrow.id) && !image.canSendToBack(arrow.id))
    }

    @Test func aMarkAddedAfterAReorderLiesOnTop() {
        var image = self.image()
        image.sendToBack(note.id)
        let later = Stroke(kind: .marker, points: [PixelPoint(x: 0, y: 0)])
        image.strokes.append(later)
        #expect(image.marks.last?.id == later.id, "The newest mark is drawn over the ones the order holds")
    }

    @Test func aDeletedMarkLeavesTheOthersInTheirOrder() {
        var image = self.image()
        image.bringToFront(marker.id)
        image.arrows.removeAll()
        #expect(image.marks.map(\.id) == [pen.id, secondPen.id, note.id, marker.id], "A stale id is skipped")
        image.sendToBack(note.id)
        #expect(image.markOrder == [note.id, pen.id, secondPen.id, marker.id], "A reorder writes live ids only")
    }

    @Test func aDuplicatedScreenshotKeepsTheOrder() {
        var image = self.image()
        image.bringToFront(arrow.id)
        let copy = image.duplicated()
        #expect(copy.marks.map(Self.markShape) == image.marks.map(Self.markShape), "The stack is the same")
        #expect(Set(copy.marks.map(\.id)).isDisjoint(with: Set(image.marks.map(\.id))), "The marks are not shared")
        #expect(copy.markOrder == copy.marks.map(\.id))
        #expect(ShotImage(source: image.source, state: image.state).marks.map(\.id) == image.marks.map(\.id))
    }

    /// Enough to tell two marks apart without their ids, so a duplicate can keep the order under new ones.
    private static func markShape(_ mark: Mark) -> String {
        switch mark {
        case .stroke(let stroke): "\(stroke.kind) \(stroke.points)"
        case .arrow(let arrow): "\(arrow.start) \(arrow.end)"
        case .note(let note): note.string
        }
    }

    /// An edit saved before marks could be reordered has no `markOrder` and opens in the old order.
    @Test func anOldSavedEditOpensWithNoOrder() throws {
        var image = self.image()
        image.bringToFront(arrow.id)
        let state = DocumentState(images: [image.state], backdrop: nil)
        let data = try JSONEncoder().encode(state)
        let reopened = try JSONDecoder().decode(DocumentState.self, from: data)
        #expect(reopened.images[0].markOrder == image.markOrder, "The order is saved")

        var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var images = try #require(json["images"] as? [[String: Any]])
        images[0].removeValue(forKey: "markOrder")
        json["images"] = images
        let old = try JSONDecoder().decode(
            DocumentState.self, from: try JSONSerialization.data(withJSONObject: json))
        #expect(old.images[0].markOrder.isEmpty)
        let opened = ShotImage(source: image.source, state: old.images[0])
        #expect(opened.marks.map(\.id) == [marker.id, pen.id, secondPen.id, arrow.id, note.id])
    }

    // MARK: Rendering

    private func document(_ image: ShotImage, backdrop: Backdrop? = nil) -> ShotDocument {
        ShotDocument(images: [image], backdrop: backdrop)
    }

    private func bytes(_ image: CGImage) -> Data? {
        image.dataProvider?.data as Data?
    }

    /// No order renders what the fixed order by kind rendered, byte for byte, so `GoldenRenderTests` keep their bytes.
    @Test(arguments: [nil, CanvasMarksTests.green])
    func noOrderRendersByteForByteAsTheOrderByKind(backdrop: Backdrop?) throws {
        let unordered = image()
        var ordered = unordered
        ordered.markOrder = [marker.id, pen.id, secondPen.id, arrow.id, note.id]
        let a = try Renderer.render(document(unordered, backdrop: backdrop))
        let b = try Renderer.render(document(ordered, backdrop: backdrop))
        #expect(a.width == b.width && a.height == b.height)
        #expect(bytes(a) == bytes(b))
    }

    /// The case in the report: an arrow brought to the front is drawn over a note, with and without a backdrop.
    @Test(arguments: [nil, CanvasMarksTests.green])
    func anArrowBroughtToTheFrontIsDrawnOverANote(backdrop: Backdrop?) throws {
        var image = self.image()
        image.strokes = []
        let doc = document(image, backdrop: backdrop)
        let origin = Layout.composition(for: doc).placements[0].imageRect.origin
        let pill = TextNoteLayout(note, shortSide: 400)
        let x = Int(origin.x + 200 + pill.box.minX + 4)
        let y = Int(origin.y + 200)

        let under = PixelGrid(try Renderer.render(doc)).pixel(x, y)
        #expect(under.b > under.r + 60, "By default the blue note covers the white arrow")

        image.bringToFront(arrow.id)
        let over = PixelGrid(try Renderer.render(document(image, backdrop: backdrop))).pixel(x, y)
        #expect(over.r > 200 && over.g > 200 && over.b > 200, "The arrow brought to the front covers the note")
    }

    // MARK: The editor

    private func makeModel(_ image: ShotImage? = nil) throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-mark-order-\(UUID().uuidString)", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let defaults = try #require(UserDefaults(suiteName: "MarkOrderTests.\(UUID().uuidString)"))
        let model = EditorModel(source: (image ?? self.image()).source, defaults: defaults, recents: recents)
        model.rememberWords([], in: model.document.activeImageID)
        if let image {
            model.apply { doc in
                doc.activeImage.strokes = image.strokes
                doc.activeImage.arrows = image.arrows
                doc.activeImage.texts = image.texts
            }
        }
        return model
    }

    /// The arrow under the note, with no lines.
    private func arrowUnderNote() -> ShotImage {
        var image = self.image()
        image.strokes = []
        return image
    }

    @Test func aHoldOnANoteOverAnArrowSendsItBackAsOneUndoStep() async throws {
        let model = try makeModel(arrowUnderNote())
        let spot = CGPoint(x: 200, y: 200)
        model.openHoldMenu(atCanvas: spot, reach: 4)
        let menu = try #require(model.holdMenu)
        #expect(menu.mark == note.id, "Notes are drawn over arrows, so the hold is on the note")
        #expect(menu.items == [.sendToBack, .arrow, .text, .pen, .hideArea, .crop], "The note is on top already")

        await model.chooseFromHoldMenu(.sendToBack)
        #expect(model.holdMenu == nil)
        #expect(model.document.activeImage.marks.map(\.id) == [note.id, arrow.id])
        model.openHoldMenu(atCanvas: spot, reach: 4)
        #expect(model.holdMenu?.mark == arrow.id, "The arrow is on top now, so the hold is on it")
        #expect(model.holdMenu?.items.first == .sendToBack && model.holdMenu?.items.contains(.bringToFront) == false)
        model.closeHoldMenu()

        model.undo()
        #expect(model.document.activeImage.marks.map(\.id) == [arrow.id, note.id], "One undo puts it back")
        model.openHoldMenu(atCanvas: CGPoint(x: 200, y: 360), reach: 4)
        #expect(model.holdMenu?.mark == nil && model.holdMenu?.items.first == .arrow, "Bare picture has no order")
    }

    @Test func aHoldOnALoneMarkOffersNoOrder() throws {
        var image = arrowUnderNote()
        image.texts = []
        let model = try makeModel(image)
        model.openHoldMenu(atCanvas: CGPoint(x: 200, y: 200), reach: 4)
        #expect(model.holdMenu?.mark == arrow.id)
        #expect(model.holdMenu?.items == [.arrow, .text, .pen, .hideArea, .crop], "Neither would change anything")
    }

    @Test func orderingWhatIsAlreadyThereAddsNoUndoStep() throws {
        let model = try makeModel(arrowUnderNote())
        let steps = model.document
        model.bringToFront(note.id)
        model.sendToBack(arrow.id)
        #expect(model.document == steps)
        model.undo()
        #expect(model.document.activeImage.texts.isEmpty, "The only step is the fixture's own")
    }

    /// A drag on an arrow under a note lifts the arrow, and the note stays over it: the preview leaves the note out
    /// and the canvas shows it on its own layer over the lifted arrow.
    @Test func aLiftedMarkStaysUnderTheMarksOverIt() async throws {
        let model = try makeModel(arrowUnderNote())
        await model.renderIdle()
        _ = try #require(model.beginArrowReshape(arrow.id))
        await model.renderIdle()
        #expect(model.previewDocument?.activeImage.texts.isEmpty == true, "The preview leaves out the note")
        #expect(model.previewDocument?.activeImage.arrows.isEmpty == true, "and the lifted arrow")
        #expect(model.liftCover?.layers.map(\.mark.id) == [note.id], "The note is drawn over the lifted arrow")
        #expect(model.liftLayer?.mark.id == arrow.id)

        model.finishArrowGesture()
        await model.renderIdle()
        #expect(model.lift == nil && model.liftCover == nil)
        #expect(model.previewDocument == model.document)
    }

    @Test func aLiftedMarkOnTopHasNothingOverIt() async throws {
        let model = try makeModel(arrowUnderNote())
        await model.renderIdle()
        _ = try #require(model.beginTextReshape(note.id))
        await model.renderIdle()
        #expect(model.previewDocument?.activeImage.arrows.count == 1, "The arrow under the note stays in the preview")
        #expect(model.liftCover?.layers.isEmpty == true)
        model.finishTextGesture()
        await model.renderIdle()
    }

    // MARK: Taps and drags

    /// TestFlight report #50: a touch where an arrow and a note overlap lands on the one drawn on top, whichever touch
    /// area took it, so an arrow brought to the front over a note is picked there, and the note again once the arrow
    /// is sent to the back.
    @Test func aTapOnTheOverlapPicksTheMarkDrawnOnTop() throws {
        let model = try makeModel(arrowUnderNote())
        let overlap = PixelPoint(x: 200, y: 200)
        let arrowOnly = PixelPoint(x: 40, y: 200)
        func picked(at point: PixelPoint, touched: UUID) -> UUID? {
            model.markTouched(at: point, pixelsPerPoint: 1, touched: touched)?.id
        }
        #expect(picked(at: overlap, touched: arrow.id) == note.id, "Notes are drawn over arrows until one is moved")

        model.bringToFront(arrow.id)
        #expect(picked(at: overlap, touched: note.id) == arrow.id, "The arrow is on top, though the note is under it")
        #expect(picked(at: overlap, touched: arrow.id) == arrow.id)
        model.tapMark(arrow.id)
        #expect(model.selection == .arrow(arrow.id))

        model.sendToBack(arrow.id)
        #expect(picked(at: overlap, touched: arrow.id) == note.id, "Sent to the back, the note over it takes the tap")
        #expect(picked(at: overlap, touched: note.id) == note.id)
        #expect(picked(at: arrowOnly, touched: arrow.id) == arrow.id, "Away from the note the arrow is still picked")
        model.tapMark(note.id)
        #expect(model.selection == .text(note.id))
        model.tapMark(note.id)
        #expect(model.editingTextID == note.id, "A tap on the picked note types in it")
    }

    @Test func aDragOnTheOverlapMovesTheMarkDrawnOnTop() throws {
        let model = try makeModel(arrowUnderNote())
        model.bringToFront(arrow.id)
        let picked = try #require(
            model.markTouched(at: PixelPoint(x: 200, y: 200), pixelsPerPoint: 1, touched: note.id))
        let origin = try #require(model.beginMarkMove(picked.id))
        model.moveMark(origin, by: CGSize(width: 0, height: 20))
        model.moveMark(origin, by: CGSize(width: 0, height: 40))
        model.finishMarkMove(origin)

        let image = model.document.activeImage
        #expect(image.arrows.first?.start == PixelPoint(x: 20, y: 240), "The arrow on top moved")
        #expect(image.arrows.first?.end == PixelPoint(x: 380, y: 240))
        #expect(image.texts.first?.center == note.center, "The note under it stayed")
        #expect(image.marks.map(\.id) == [note.id, arrow.id], "A move keeps the order")
        model.undo()
        #expect(model.document.activeImage.arrows.first == arrow, "The move is one undo step")
    }

    /// Draw picks lines and arrows in the same order: where a line crosses an arrow, the one drawn on top.
    @Test func inDrawATapPicksTheLineOrArrowDrawnOnTop() throws {
        var image = arrowUnderNote()
        image.texts = []
        let line = Stroke(kind: .pen, points: [PixelPoint(x: 200, y: 100), PixelPoint(x: 200, y: 300)])
        image.strokes = [line]
        let model = try makeModel(image)
        model.open(.draw)
        model.tapInDraw(at: PixelPoint(x: 200, y: 200), reach: 4)
        #expect(model.selection == .arrow(arrow.id), "Arrows are drawn over lines until one is moved")
        #expect(model.panel == .arrow)

        model.bringToFront(line.id)
        model.open(.draw)
        model.tapInDraw(at: PixelPoint(x: 200, y: 200), reach: 4)
        #expect(model.selection == .stroke(line.id), "The line brought to the front is picked")
        #expect(model.panel == .draw)
    }
}
