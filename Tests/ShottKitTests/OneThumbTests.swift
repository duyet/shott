import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// The one-thumb editor (docs/design/one-thumb.md): a tap on a word hides it, a tap on bare picture shows the dock or
/// folds it away, and a two-finger tap undoes.
@MainActor
struct OneThumbTests {
    private let first = PixelRect(x: 20, y: 40, width: 60, height: 20)
    private let second = PixelRect(x: 100, y: 40, width: 60, height: 20)
    private let bare = CGPoint(x: 100, y: 300)

    private func makeModel(words: [PixelRect] = []) throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-onethumb-\(UUID().uuidString)", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let defaults = try #require(UserDefaults(suiteName: "OneThumbTests.\(UUID().uuidString)"))
        let source = SourceImage(RenderFixture.image(width: 200, height: 400))
        let model = EditorModel(source: source, defaults: defaults, recents: recents)
        model.rememberWords(words, in: model.document.activeImageID)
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
}
