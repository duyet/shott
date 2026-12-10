import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// The one-thumb editor (docs/design/one-thumb.md): a tap on a word hides it, a tap on bare picture shows the dock or
/// folds it away, a two-finger tap undoes, and a hold opens the menu at the finger.
@MainActor
struct OneThumbTests {
    private let first = PixelRect(x: 20, y: 40, width: 60, height: 20)
    private let second = PixelRect(x: 100, y: 40, width: 60, height: 20)
    private let bare = CGPoint(x: 100, y: 300)

    /// `words` nil is a screenshot no look has read yet.
    private func makeModel(words: [PixelRect]? = []) throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-onethumb-\(UUID().uuidString)", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let defaults = try #require(UserDefaults(suiteName: "OneThumbTests.\(UUID().uuidString)"))
        let source = SourceImage(RenderFixture.image(width: 200, height: 400))
        let model = EditorModel(source: source, defaults: defaults, recents: recents)
        if let words { model.rememberWords(words, in: model.document.activeImageID) }
        return model
    }

    private func center(_ rect: PixelRect) -> CGPoint { CGPoint(x: rect.cgRect.midX, y: rect.cgRect.midY) }

    /// The quickest way to hide a found word: one tap adds one text box over that word alone, as one undo step, and
    /// picks it so the tray shows its options.
    @Test func aTapOnAWordHidesItAsOneUndoStep() throws {
        let model = try makeModel(words: [first, second])
        #expect(model.tappableWords() == [first, second])

        model.tapPicture(at: center(first))
        let box = try #require(model.selectedRedaction)
        #expect(model.document.activeImage.redactions == [box], "One tap adds one box")
        #expect(box.target == .text(boxes: [first]))
        #expect(model.wordsHiddenByTap == 1, "The haptic follows this count")
        #expect(model.trayTool == .redact && model.dockIsShown, "The tray shows the box's options")
        #expect(!model.showsDock, "The dock is up for the box, not because it was asked for")

        model.undo()
        #expect(model.document.activeImage.redactions.isEmpty)
        #expect(!model.canUndo, "The tap was one step")
    }

    /// A hidden word is not offered again, or a second tap would stack a second box on it. Undo offers it again.
    @Test func aHiddenWordIsNoLongerTappable() throws {
        let model = try makeModel(words: [first, second])
        model.tapPicture(at: center(first))
        #expect(model.tappableWords() == [second])

        model.tapPicture(at: center(first))
        #expect(model.document.activeImage.redactions.count == 1, "A tap on the box picks it")
        model.undo()
        #expect(model.tappableWords() == [first, second])
    }

    /// An area box over a word hides it too, and a word cut away by the crop cannot be tapped.
    @Test func wordsUnderABoxOrOutsideTheCropAreLeftOut() throws {
        let model = try makeModel(words: [first, second])
        model.apply {
            $0.activeImage.redactions.append(
                Redaction(rect: PixelRect(x: 90, y: 30, width: 90, height: 50), style: .solid, target: .area))
        }
        #expect(model.tappableWords() == [first])
        model.apply { $0.activeImage.crop = PixelRect(x: 0, y: 200, width: 200, height: 200) }
        #expect(model.tappableWords().isEmpty)
        #expect(!model.hasTappableWords)
    }

    /// With a tool other than Hide open a tap belongs to that tool, so it hides no word.
    @Test func aWordIsHiddenOnlyWithNoToolOpenOrInHide() throws {
        let model = try makeModel(words: [first])
        model.open(.crop)
        model.tapPicture(at: center(first))
        #expect(model.document.activeImage.redactions.isEmpty)
        model.open(.redact)
        model.tapPicture(at: center(first))
        #expect(model.document.activeImage.redactions.count == 1)
    }

    /// At rest only the action row shows. A tap on bare picture brings the dock up and the next one folds it away.
    @Test func aTapOnBarePictureTogglesTheDock() throws {
        let model = try makeModel(words: [first])
        #expect(!model.dockIsShown, "The picture has the room on open")
        model.tapPicture(at: bare)
        #expect(model.showsDock && model.dockIsShown)
        #expect(model.document.activeImage.redactions.isEmpty && !model.canUndo, "Showing the dock is no edit")
        model.tapPicture(at: bare)
        #expect(!model.dockIsShown)
        model.tapMargin()
        #expect(model.dockIsShown, "The page around the picture is bare too")
    }

    /// A tap away from a picked box lets go of it first. The dock, which was up only for the box, folds with it.
    @Test func aTapAwayLetsGoOfThePickedBox() throws {
        let model = try makeModel(words: [first])
        model.tapPicture(at: center(first))
        #expect(model.dockIsShown)
        model.tapPicture(at: bare)
        #expect(model.selection == nil && !model.dockIsShown)
        #expect(model.document.activeImage.redactions.count == 1, "The box stays")
    }

    /// An open tool keeps the dock up: a tap on bare picture does not fold it, and a tap on the tool puts it away.
    @Test func anOpenToolKeepsTheDockUp() throws {
        let model = try makeModel()
        model.toggleInDock(.redact)
        #expect(model.panel == .redact && model.showsDock)
        model.tapPicture(at: bare)
        #expect(model.panel == .redact && model.dockIsShown)
        model.toggleInDock(.redact)
        #expect(model.panel == nil && model.trayTool == nil)
        #expect(model.dockIsShown, "The tray is at rest, with the tools still up")
    }

    /// A tap on the tool of what is picked lets go of it, since nothing has a Done.
    @Test func aTapOnThePickedMarksToolPutsItsOptionsAway() throws {
        let model = try makeModel(words: [first])
        model.tapPicture(at: center(first))
        model.toggleInDock(.redact)
        #expect(model.selection == nil && model.panel == nil && model.trayTool == nil)
    }

    /// A two-finger tap undoes one step. Its first finger lands as a tap of its own, which must not count: the dock
    /// stays as it was, and the tap its last finger makes is ignored.
    @Test func aTwoFingerTapUndoesOneStep() throws {
        let model = try makeModel(words: [first, second])
        model.hide(first)
        model.hide(second)
        model.tapPicture(at: bare)
        #expect(model.selection == nil)

        model.tapPicture(at: bare)
        #expect(model.showsDock, "The first finger read as a tap")
        model.undoByTwoFingerTap()
        #expect(!model.showsDock, "That tap is taken back")
        #expect(model.document.activeImage.redactions.count == 1, "One step is undone")
        model.tapPicture(at: bare)
        #expect(!model.showsDock, "The lifting finger's tap is ignored")
        #expect(model.canUndo && model.canRedo)
    }

    /// When the first finger of a two-finger tap lands on a word, that word's box is taken back and then one real
    /// step is undone.
    @Test func aTwoFingerTapOnAWordDoesNotHideIt() throws {
        let model = try makeModel(words: [first, second])
        model.hide(first)
        model.tapPicture(at: bare)
        model.tapPicture(at: center(second))
        #expect(model.document.activeImage.redactions.count == 2)
        model.undoByTwoFingerTap()
        #expect(model.document.activeImage.redactions.isEmpty)
    }

    /// A double tap zooms. The word its first tap hid shows again.
    @Test func aDoubleTapTakesBackTheWordItsFirstTapHid() throws {
        let model = try makeModel(words: [first])
        model.tapPicture(at: center(first))
        model.takeBackWordTap()
        #expect(model.document.activeImage.redactions.isEmpty && model.selection == nil)
        model.takeBackWordTap()
        #expect(!model.canUndo, "Nothing more is taken back")
    }

    /// One tap on a gradient in the tray at rest sets the backdrop as one undo step.
    @Test func aQuickBackdropIsOneUndoStep() throws {
        let model = try makeModel()
        let preset = try #require(BackdropPresets.gradients.last)
        model.chooseBackdropGradient(preset.id)
        guard case .gradient(let id, _, _, _)? = model.document.backdrop?.fill else {
            Issue.record("The backdrop is not a gradient")
            return
        }
        #expect(id == preset.id && model.panel == nil)
        model.undo()
        #expect(model.document.backdrop == nil && !model.canUndo)
    }

    /// One Vision pass gives both the private details and every word, so a tap on a word needs no second look.
    @Test func oneScanGivesTheWordsAndThePrivateDetails() async throws {
        let image = Fixtures.text(
            ["Hello Shott", "mail me at ada@example.com"], width: 1200, height: 400, fontSize: 64)
        let scan = try await TextFinder.scan(in: image)
        #expect(scan.words.count >= 4, "Every word has a box")
        #expect(!scan.sensitive.isEmpty && scan.sensitive.count < scan.words.count, "Only the address is private")
        let sensitive = try await TextFinder.sensitiveBoxes(in: image)
        #expect(sensitive == scan.sensitive)
    }

    // MARK: The hold menu

    /// A hold opens the menu at the finger with the five tools. Copy words joins them only on a word, or while the
    /// screenshot's words are not read yet, so the words can always be copied. Opening it is no edit.
    @Test func aHoldOpensTheMenuWithCopyWordsOnAWord() throws {
        let model = try makeModel(words: [first])
        model.openHoldMenu(atCanvas: bare)
        let menu = try #require(model.holdMenu)
        #expect(menu.items == [.arrow, .text, .pen, .hideArea, .crop])
        #expect(menu.point == bare && menu.canvasPoint == bare, "One screenshot with no backdrop is its own canvas")
        #expect(!model.canUndo && model.selection == nil)

        model.closeHoldMenu()
        #expect(model.holdMenu == nil && !model.canUndo, "A tap outside changes nothing")

        model.openHoldMenu(atCanvas: center(first))
        #expect(model.holdMenu?.items.last == .copyWords)

        let unread = try makeModel(words: nil)
        unread.openHoldMenu(atCanvas: bare)
        #expect(unread.holdMenu?.items.last == .copyWords, "No look has read this screenshot yet")
    }

    /// A word a box hides has nothing left to copy.
    @Test func aHiddenWordOffersNoCopy() throws {
        let model = try makeModel(words: [first])
        model.tapPicture(at: center(first))
        model.openHoldMenu(atCanvas: center(first))
        #expect(model.holdMenu?.items == [.arrow, .text, .pen, .hideArea, .crop])
    }

    /// Arrow lands where the finger held: its head is on that spot, it is picked, and it is one undo step.
    @Test func anArrowFromTheMenuPointsAtTheHeldSpot() async throws {
        let model = try makeModel()
        model.openHoldMenu(atCanvas: bare)
        await model.chooseFromHoldMenu(.arrow)
        let arrow = try #require(model.selectedArrow)
        #expect(model.holdMenu == nil)
        #expect(arrow.end == PixelPoint(bare), "The head is where the finger held")
        #expect(arrow.start == PixelPoint(x: 56, y: 344), "The tail runs down and to the left")
        #expect(model.trayTool == .arrow, "The tray shows the arrow's options")
        model.undo()
        #expect(model.document.activeImage.arrows.isEmpty && !model.canUndo)
    }

    /// Near the canvas's edge the tail turns the other way, so the whole arrow stays on the canvas.
    @Test func anArrowFromTheMenuStaysOnTheCanvas() async throws {
        let model = try makeModel()
        model.openHoldMenu(atCanvas: CGPoint(x: 5, y: 395))
        await model.chooseFromHoldMenu(.arrow)
        let arrow = try #require(model.selectedArrow)
        #expect(arrow.end == PixelPoint(x: 5, y: 395))
        #expect(arrow.start == PixelPoint(x: 49, y: 351))
    }

    /// Text lands where the finger held: a note centered there, with its words being typed.
    @Test func aNoteFromTheMenuIsTypedAtTheHeldSpot() async throws {
        let model = try makeModel()
        model.openHoldMenu(atCanvas: bare)
        await model.chooseFromHoldMenu(.text)
        let note = try #require(model.selectedText)
        #expect(note.center == PixelPoint(bare))
        #expect(model.document.activeImage.texts.count == 1, "Opening Text adds no second note")
        #expect(model.panel == .text && model.editingTextID == note.id && model.isEditingPlaceholder)
    }

    /// Pen opens Draw with the pen, whatever mode was used last, and Crop opens Crop.
    @Test func penAndCropFromTheMenuOpenTheirTools() async throws {
        let model = try makeModel()
        model.chooseDrawMode(.eraser)
        model.openHoldMenu(atCanvas: bare)
        await model.chooseFromHoldMenu(.pen)
        #expect(model.panel == .draw && model.drawMode == .pen && model.holdMenu == nil)

        model.closeTray()
        model.openHoldMenu(atCanvas: bare)
        await model.chooseFromHoldMenu(.crop)
        #expect(model.panel == .crop && model.holdMenu == nil)
        #expect(!model.canUndo, "Opening a tool is no edit")
    }

    /// Hide area adds one picked box around the held spot, inside the picture.
    @Test func hideAreaFromTheMenuAddsABoxAtTheHeldSpot() async throws {
        let model = try makeModel()
        model.openHoldMenu(atCanvas: CGPoint(x: 195, y: 300))
        await model.chooseFromHoldMenu(.hideArea)
        let box = try #require(model.selectedRedaction)
        #expect(model.document.activeImage.redactions == [box])
        #expect(box.rect.cgRect.contains(CGPoint(x: 195, y: 300)))
        #expect(CGRect(x: 0, y: 0, width: 200, height: 400).contains(box.rect.cgRect), "Kept inside the picture")
        model.undo()
        #expect(model.document.activeImage.redactions.isEmpty && !model.canUndo)
    }

    /// The menu belongs to the moment of the hold: an undo, or a tool opened from the dock, puts it away.
    @Test func theMenuLeavesWithAnUndoOrATool() throws {
        let model = try makeModel(words: [first])
        model.tapPicture(at: center(first))
        model.openHoldMenu(atCanvas: bare)
        model.undo()
        #expect(model.holdMenu == nil)
        model.openHoldMenu(atCanvas: bare)
        model.toggleInDock(.crop)
        #expect(model.holdMenu == nil)
    }

    /// A tap on a word tells the canvas which box to fade the word into.
    @Test func aTapOnAWordNamesTheBoxToFadeInto() throws {
        let model = try makeModel(words: [first])
        #expect(model.wordFade == nil)
        model.tapPicture(at: center(first))
        let box = try #require(model.selectedRedaction)
        #expect(model.wordFade == EditorModel.WordFade(id: box.id, rect: box.rect))
    }

    /// A point left of the screenshot: on the backdrop once the edit has one.
    private let outside = CGPoint(x: -10, y: 200)

    /// The backdrop is the quickest way to its own tool: with no tool open and nothing picked, a tap on it brings the
    /// dock up with Backdrop open. An edit with no backdrop has nothing to open, and a tap on the screenshot keeps
    /// its meaning.
    @Test func aTapOnTheBackdropOpensBackdrop() throws {
        let model = try makeModel()
        model.tapPicture(at: outside)
        #expect(model.panel == nil && model.showsDock, "With no backdrop the tap only shows the dock")
        model.toggleInDock(.backdrop)
        model.toggleInDock(.backdrop)
        #expect(model.document.backdrop != nil && model.panel == nil)
        #expect(model.isOnBackdrop(outside) && !model.isOnBackdrop(bare))

        model.foldDock()
        model.tapPicture(at: bare)
        #expect(model.panel == nil && model.showsDock, "A tap on the screenshot still only shows the dock")

        model.foldDock()
        model.tapPicture(at: outside)
        #expect(model.panel == .backdrop && model.trayTool == .backdrop && model.dockIsShown)
    }

    /// The tap must not fight what is already going on: with a box picked the first tap only lets go of it, and an
    /// open tool keeps the tap for itself.
    @Test func aTapOnTheBackdropLetsGoFirstAndLeavesAnOpenToolAlone() throws {
        let model = try makeModel(words: [first])
        model.toggleInDock(.backdrop)
        model.toggleInDock(.backdrop)
        model.tapPicture(at: center(first))
        #expect(model.selection != nil)
        model.tapPicture(at: outside)
        #expect(model.selection == nil && model.panel == nil, "The first tap only lets go of the box")

        model.toggleInDock(.redact)
        model.tapPicture(at: outside)
        #expect(model.panel == .redact, "Hide keeps the tap")
    }

    /// A double tap zooms, so the Backdrop its first tap opened closes again and the dock is as it was.
    @Test func aDoubleTapTakesTheBackdropTapBack() throws {
        let model = try makeModel()
        model.toggleInDock(.backdrop)
        model.foldDock()
        model.tapPicture(at: outside)
        #expect(model.panel == .backdrop)
        model.takeBackWordTap()
        #expect(model.panel == nil && !model.dockIsShown)
    }

    /// The action row's Tools button folds the dock whatever is open, so there is always one visible way back to the
    /// bare picture.
    @Test func foldingTheDockPutsTheOpenToolAway() throws {
        let model = try makeModel()
        model.toggleInDock(.redact)
        model.foldDock()
        #expect(model.panel == nil && model.selection == nil && !model.dockIsShown)
    }

    /// Crop is a mode with Cancel and Done. Cancel puts the picture back as it was when Crop opened, however many
    /// turns and trims were made, and closes Crop.
    @Test func cancelInCropPutsThePictureBack() throws {
        let model = try makeModel()
        let before = model.document
        model.toggleInDock(.crop)
        model.rotateClockwise()
        model.rotateClockwise()
        #expect(model.document != before)
        model.cancelCrop()
        #expect(model.document == before, "Cancel takes back every change made in Crop")
        #expect(model.panel == nil)
    }
}
