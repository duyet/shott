import CoreGraphics
import Foundation
import Testing
@testable import Shott

@MainActor
struct TextEditingTests {
    private func makeModel(defaults: UserDefaults? = nil) throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-text-\(UUID().uuidString)", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let source = SourceImage(RenderFixture.image(width: 200, height: 400))
        return EditorModel(source: source, defaults: try defaults ?? makeDefaults(), recents: recents)
    }

    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "TextEditingTests.\(UUID().uuidString)"))
    }

    /// Types words the way the field does: one change per letter, then Done.
    private func type(_ words: String, in model: EditorModel) {
        for end in words.indices.dropFirst() + [words.endIndex] {
            model.setTextString(String(words[..<end]))
        }
        model.finishEditingText()
    }

    /// A tap adds a note and starts typing. However many letters are typed, adding and typing are one undo step.
    @Test func addingAndTypingIsOneUndoStep() throws {
        let model = try makeModel()
        model.open(.text)
        #expect(model.isSelecting, "The Text tool takes touches on the image")
        model.addText(at: PixelPoint(x: 100, y: 120))
        #expect(model.isEditingText)
        type("Look here", in: model)
        #expect(!model.isEditingText)
        let note = try #require(model.selectedText)
        #expect(model.document.activeImage.texts == [note])
        #expect(note.string == "Look here" && note.center == PixelPoint(x: 100, y: 120))

        model.undo()
        #expect(model.document.activeImage.texts.isEmpty)
        #expect(!model.canUndo, "The add and the letters were one step")
        model.redo()
        #expect(model.document.activeImage.texts == [note])
    }

    /// A tap that adds a note and is left with no words leaves nothing: no note, no step for Undo.
    @Test func aNoteLeftEmptyLeavesNothing() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 50, y: 50))
        model.setTextString("  ")
        model.finishEditingText()
        #expect(model.document.activeImage.texts.isEmpty)
        #expect(model.selectedText == nil)
        #expect(!model.canUndo)
    }

    /// Typing ends on every way out of it: picking something else, another tool, Undo and Copy. An empty note never
    /// survives one, or the bar would mark Text in use for nothing.
    @Test func everyWayOutOfTypingEndsIt() async throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 50, y: 50))
        model.selectArrow(nil)
        model.addArrow()
        #expect(!model.isEditingText && model.document.activeImage.texts.isEmpty, "Picking an arrow ends the typing")

        model.addText(at: PixelPoint(x: 50, y: 50))
        model.open(.crop)
        #expect(!model.isEditingText && !model.isInUse(.text), "Another tool ends the typing")

        model.addText(at: PixelPoint(x: 50, y: 50))
        model.setTextString("Hi")
        _ = try await model.exportPNG()
        #expect(!model.isEditingText && model.document.activeImage.texts.count == 1, "Copy keeps the typed words")
    }

    /// Editing a note's words again is one more step, and emptying it removes the note as that step.
    @Test func retypingAndEmptyingANoteAreSteps() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 100, y: 100))
        type("Hi", in: model)
        let note = try #require(model.selectedText)

        model.editText(note.id)
        type("Hello", in: model)
        #expect(model.selectedText?.string == "Hello")
        model.undo()
        #expect(model.document.activeImage.texts.first?.string == "Hi")
        model.redo()

        model.editText(note.id)
        model.setTextString("")
        model.finishEditingText()
        #expect(model.document.activeImage.texts.isEmpty)
        model.undo()
        #expect(model.document.activeImage.texts.first?.string == "Hello")
    }

    /// A move is one step, and a move while typing belongs to the typing's step.
    @Test func movingANoteIsOneUndoStep() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 100, y: 100))
        type("Hi", in: model)
        let id = try #require(model.selectedTextID)
        let origin = try #require(model.beginTextReshape(id))
        #expect(model.isReshaping, "Its bar hides while it moves")
        for x in [110.0, 130, 150] {
            var moved = origin
            moved.center = PixelPoint(x: x, y: 200)
            model.setText(moved)
        }
        model.finishTextGesture()
        #expect(!model.isReshaping)
        #expect(model.selectedText?.center == PixelPoint(x: 150, y: 200))
        model.undo()
        #expect(model.selectedText?.center == PixelPoint(x: 100, y: 100))
    }

    /// The last look is the next note's look, in this editor and the next one. Reset puts it back.
    @Test func theLastChoicesAreRemembered() throws {
        let defaults = try makeDefaults()
        let first = try makeModel(defaults: defaults)
        #expect(first.activeText.style == .label && first.activeText.font == .rounded)
        #expect(first.activeText.align == .center && first.activeText.tint == .coral)
        #expect(first.activeText.size == TextNote.defaultSize)
        first.chooseTextStyle(.outline)
        first.chooseTextFont(.serif)
        first.chooseTextAlign(.leading)
        first.chooseTextTint(.blue)
        first.chooseTextSize(0.8)

        let second = try makeModel(defaults: defaults)
        second.addText(at: PixelPoint(x: 10, y: 10))
        let note = try #require(second.selectedText)
        #expect(note.style == .outline && note.font == .serif && note.align == .leading)
        #expect(note.tint == .blue && note.size == 0.8)

        EditorModel.resetChoices(in: defaults)
        let third = try makeModel(defaults: defaults)
        #expect(third.activeText.style == .label && third.activeText.font == .rounded)
        #expect(third.activeText.align == .center && third.activeText.tint == .coral)
        #expect(third.activeText.size == TextNote.defaultSize)
    }

    @Test func aChoiceRestylesThePickedNoteAsOneStep() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 100, y: 100))
        type("Hi", in: model)
        model.chooseTextStyle(.highlight)
        model.chooseTextTint(.ink)
        #expect(model.selectedText?.style == .highlight && model.selectedText?.tint == .ink)
        model.undo()
        #expect(model.selectedText?.tint == .coral && model.selectedText?.style == .highlight)
    }

    /// One thing is picked at a time, so one bar shows at a time.
    @Test func pickingANoteLetsGoOfTheArrowAndBack() throws {
        let model = try makeModel()
        model.addArrow()
        let arrow = try #require(model.selectedArrow)
        model.addText(at: PixelPoint(x: 100, y: 100))
        type("Hi", in: model)
        #expect(model.selectedArrow == nil && model.selectedText != nil)
        model.selectArrow(arrow.id)
        #expect(model.selectedText == nil)
        model.selectRedaction(at: CGPoint(x: 190, y: 390))
        #expect(model.selection == nil)
    }

    @Test func thePickedNoteStaysPickedWhenTheTextToolCloses() throws {
        let model = try makeModel()
        model.open(.text)
        model.addTextInView()
        type("Hi", in: model)
        let note = try #require(model.selectedText)
        model.panel = nil
        #expect(model.selectedText == note, "Its bar is there when the panel closes")
        model.open(.draw)
        #expect(model.selectedText == nil)
    }

    /// Two notes added from the panel must not sit exactly on each other, or only one would show.
    @Test func eachAddedNoteSitsOffsetFromThePreviousOne() throws {
        let model = try makeModel()
        model.addTextInView()
        type("One", in: model)
        model.addTextInView()
        type("Two", in: model)
        let centers = model.document.activeImage.texts.map(\.center)
        #expect(centers.count == 2 && centers[0] != centers[1])
    }

    @Test func deletingThePickedNoteIsOneUndoStep() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 100, y: 100))
        type("Hi", in: model)
        model.deleteSelectedText()
        #expect(model.document.activeImage.texts.isEmpty && model.selectedText == nil)
        model.undo()
        #expect(model.document.activeImage.texts.count == 1)
    }

    /// A turn moves the note with the picture and keeps its words upright.
    @Test func notesTurnWithThePictureAndStayUpright() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 20, y: 300))
        type("Hi", in: model)
        model.rotateClockwise()
        let turned = try #require(model.selectedText)
        #expect(turned.center == PixelPoint(x: 100, y: 20))
        #expect(turned.rotation == 0)
    }

    /// What Copy exports has the note on it.
    @Test func theExportHasTheNote() async throws {
        let model = try makeModel()
        model.chooseTextTint(.blue)
        model.chooseTextSize(1)
        model.addText(at: PixelPoint(x: 100, y: 200))
        type("Hi", in: model)
        let png = try await model.exportPNG()
        let provider = try #require(CGDataProvider(data: png as CFData))
        let image = try #require(
            CGImage(pngDataProviderSource: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let note = try #require(model.selectedText)
        let box = TextNoteLayout(note, shortSide: 200).bounds
        // Inside the pill, between its edge and the words.
        let pixel = PixelGrid(image).pixel(Int(box.minX) + 3, 200)
        #expect(abs(pixel.r - 0x3B) <= 3 && abs(pixel.g - 0x82) <= 3 && abs(pixel.b - 0xF6) <= 3)
    }
}
