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

    private func type(_ words: String, in model: EditorModel) {
        if !model.isEditingText, let id = model.selectedTextID { model.editText(id) }
        for end in words.indices.dropFirst() + [words.endIndex] {
            model.setTextString(String(words[..<end]))
        }
        model.finishEditingText()
    }

    @Test func openingTextAddsAPlaceholderNote() throws {
        let model = try makeModel()
        model.open(.text)
        #expect(model.isSelecting, "The Text tool takes touches on the image")
        let note = try #require(model.selectedText)
        #expect(model.document.activeImage.texts == [note])
        #expect(note.string == TextNote.placeholder && note.center == PixelPoint(x: 100, y: 200))
        #expect(model.isEditingText && model.isEditingPlaceholder, "The words are typed at once")

        model.open(.text)
        #expect(model.document.activeImage.texts == [note], "A note that is picked stays the one the panel works on")

        model.undo()
        #expect(model.document.activeImage.texts.isEmpty)
        #expect(!model.canUndo, "The placeholder was one step")
        model.redo()
        #expect(model.document.activeImage.texts == [note])
    }

    @Test func aTapAddsAPlaceholderAtThePoint() throws {
        let model = try makeModel()
        model.chooseTextStyle(.outline)
        model.open(.text)
        model.addText(at: PixelPoint(x: 100, y: 120))
        #expect(model.document.activeImage.texts.count == 2)
        let note = try #require(model.selectedText)
        #expect(note.string == TextNote.placeholder && note.center == PixelPoint(x: 100, y: 120))
        #expect(note.style == .outline && !model.isEditingText)
        model.undo()
        #expect(model.document.activeImage.texts.count == 1, "The tap was one step")
    }

    @Test func editingReplacesThePlaceholder() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 100, y: 120))
        let id = try #require(model.selectedTextID)
        model.editText(id)
        #expect(model.isEditingText && model.isEditingPlaceholder)
        type("Look here", in: model)
        #expect(!model.isEditingText)
        #expect(model.selectedText?.string == "Look here")
        #expect(model.selectedText?.center == PixelPoint(x: 100, y: 120))

        model.undo()
        #expect(model.selectedText?.string == TextNote.placeholder, "The words were one step")
        model.undo()
        #expect(model.document.activeImage.texts.isEmpty)
    }

    @Test func aNoteNeverEditedKeepsThePlaceholder() async throws {
        let model = try makeModel()
        model.open(.text)
        let png = try await model.exportPNG()
        #expect(!png.isEmpty)
        #expect(model.document.activeImage.texts.map(\.string) == [TextNote.placeholder])
    }

    @Test func clearingTheWordsDeletesTheNote() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 50, y: 50))
        let id = try #require(model.selectedTextID)
        model.editText(id)
        model.setTextString("  ")
        model.finishEditingText()
        #expect(model.document.activeImage.texts.isEmpty)
        #expect(model.selectedText == nil)
        model.undo()
        #expect(model.document.activeImage.texts.first?.string == TextNote.placeholder)
    }

    /// Typing ends on every way out of it: picking something else, another tool, Undo and Copy. An empty note never
    /// survives one, or the bar would mark Text in use for nothing.
    @Test func everyWayOutOfTypingEndsIt() async throws {
        let model = try makeModel()
        func emptyEdit(at point: PixelPoint) {
            model.addText(at: point)
            if let id = model.selectedTextID { model.editText(id) }
            model.setTextString("")
        }
        emptyEdit(at: PixelPoint(x: 50, y: 50))
        model.selectArrow(nil)
        model.addArrow()
        #expect(!model.isEditingText && model.document.activeImage.texts.isEmpty, "Picking an arrow ends the typing")

        emptyEdit(at: PixelPoint(x: 50, y: 50))
        model.open(.crop)
        #expect(!model.isEditingText && !model.isInUse(.text), "Another tool ends the typing")

        model.addText(at: PixelPoint(x: 50, y: 50))
        if let id = model.selectedTextID { model.editText(id) }
        model.setTextString("Hi")
        _ = try await model.exportPNG()
        #expect(!model.isEditingText && model.document.activeImage.texts.count == 1, "Copy keeps the typed words")
    }

    @Test func retypingAndEmptyingANoteAreSteps() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 100, y: 100))
        type("Hi", in: model)
        let note = try #require(model.selectedText)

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

    @Test func theHandleSizesANoteWhileItIsTypedIn() async throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 100, y: 200))
        let id = try #require(model.selectedTextID)
        model.editText(id)
        #expect(model.lift?.mark == .text(id) && model.lift?.isHeld == true, "Typing lifts the note")
        model.setTextString("Hi")
        let origin = try #require(model.beginTextReshape(id))
        let token = model.lift?.token
        var bigger = origin
        bigger.size = origin.size + 0.3
        model.setText(bigger)
        model.finishTextGesture()
        #expect(model.isEditingText, "The handle does not end the typing")
        #expect(model.lift?.token == token && model.lift?.isHeld == true, "The note stays lifted while it is typed in")
        model.setTextString("Hi there")
        model.finishEditingText()
        await model.renderIdle()
        #expect(model.lift == nil, "The lift is let go once the preview has the note")
        #expect(model.selectedText?.string == "Hi there" && model.selectedText?.size == bigger.size)
        model.undo()
        #expect(model.selectedText?.string == TextNote.placeholder && model.selectedText?.size == origin.size)
    }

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
        type("Hi", in: model)
        let note = try #require(model.selectedText)
        model.panel = nil
        #expect(model.selectedText == note, "Its bar is there when the panel closes")
        model.open(.draw)
        #expect(model.selectedText == nil)
    }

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

    @Test func notesTurnWithThePictureAndStayUpright() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 20, y: 300))
        type("Hi", in: model)
        model.rotateClockwise()
        let turned = try #require(model.selectedText)
        #expect(turned.center == PixelPoint(x: 100, y: 20))
        #expect(turned.rotation == 0)
    }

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
        let pixel = PixelGrid(image).pixel(Int(box.minX) + 3, 200)
        #expect(abs(pixel.r - 0x3B) <= 3 && abs(pixel.g - 0x82) <= 3 && abs(pixel.b - 0xF6) <= 3)
    }

    @Test func theHandleSizesPastTheSliderInOneStep() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 100, y: 200))
        let id = try #require(model.selectedTextID)
        let origin = try #require(model.beginTextReshape(id))
        var sizes: [Double] = []
        for ratio in [1.3, 1.8, 2.4, 3] {
            var next = origin
            let fontSize = TextNoteLayout.fontSize(origin.size, shortSide: 200) * ratio
            next.size = model.clampedTextSize(TextNoteLayout.size(forFontSize: fontSize, shortSide: 200), for: origin)
            model.setText(next)
            sizes.append(next.size)
        }
        model.finishTextGesture()
        #expect(sizes == sizes.sorted() && Set(sizes).count == sizes.count, "Each step is a size of its own")
        let grown = try #require(model.selectedText)
        #expect(grown.size > 1, "The note is bigger than the slider's top")
        model.undo()
        #expect(model.selectedText?.size == origin.size)
        #expect(model.document.activeImage.texts.count == 1, "The drag was one step, and the add is still there")
    }

    @Test func aNoteCanGrowUntilItFillsThePicture() throws {
        let model = try makeModel()
        model.addText(at: PixelPoint(x: 100, y: 200))
        let note = try #require(model.selectedText)
        let size = model.clampedTextSize(TextNoteLayout.maxSize, for: note)
        #expect(size > 1 && size < TextNoteLayout.maxSize)
        var big = note
        big.size = size
        let bounds = TextNoteLayout(big, shortSide: 200).bounds
        #expect(bounds.width <= 201 && bounds.width > 197, "As wide as the picture: \(bounds)")
        #expect(model.clampedTextSize(-3, for: note) == 0, "The small minimum")

        model.chooseTextSize(1)
        #expect(model.selectedText?.size == 1)
        model.chooseTextSize(TextNoteLayout.maxSize)
        #expect(abs((model.selectedText?.size ?? 0) - size) < 1e-6)
        #expect(model.textSize == 1, "The next note starts at a slider size")
    }
}
