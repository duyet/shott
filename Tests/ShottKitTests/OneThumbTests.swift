import CoreGraphics
import Foundation
import Testing
@testable import Shott

@MainActor
struct OneThumbTests {
    private let first = PixelRect(x: 20, y: 40, width: 60, height: 20)
    private let second = PixelRect(x: 100, y: 40, width: 60, height: 20)
    private let bare = CGPoint(x: 100, y: 300)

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

    @Test func aHiddenWordIsNoLongerTappable() throws {
        let model = try makeModel(words: [first, second])
        model.tapPicture(at: center(first))
        #expect(model.tappableWords() == [second])

        model.tapPicture(at: center(first))
        #expect(model.document.activeImage.redactions.count == 1, "A tap on the box picks it")
        model.undo()
        #expect(model.tappableWords() == [first, second])
    }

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

    @Test func aWordIsHiddenOnlyWithNoToolOpenOrInHide() throws {
        let model = try makeModel(words: [first])
        model.open(.crop)
        model.tapPicture(at: center(first))
        #expect(model.document.activeImage.redactions.isEmpty)
        model.open(.redact)
        model.tapPicture(at: center(first))
        #expect(model.document.activeImage.redactions.count == 1)
    }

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

    /// A double tap zooms. Its first tap may toggle the dock, which moves the picture, so the second tap can land
    /// on a box it put under the finger: the toggle is taken back and no box is picked.
    @Test func aQuickSecondTapOnABoxTakesBackTheDockToggle() throws {
        let model = try makeModel(words: [first])
        model.tapPicture(at: center(first))
        model.toggleInDock(.redact)
        model.tapPicture(at: bare)
        let wasShown = model.showsDock
        model.tapPicture(at: center(first))
        #expect(model.showsDock == !wasShown, "The dock toggles back, as a double tap's two taps do")
        #expect(model.selection == nil, "The box is not picked")
        #expect(model.document.activeImage.redactions.count == 1, "The box stays")
    }

    /// A double tap on a box zooms: its second tap lets go of the box instead of picking it again.
    @Test func aSecondQuickTapOnABoxLetsGoOfIt() throws {
        let model = try makeModel(words: [first])
        model.tapPicture(at: center(first))
        model.tapPicture(at: bare)
        model.tapPicture(at: center(first))
        #expect(model.selectedRedaction != nil, "The first tap picks the box")
        model.tapPicture(at: center(first))
        #expect(model.selection == nil, "The second tap of a double tap lets go")
        #expect(model.document.activeImage.redactions.count == 1, "The box stays")
    }

    /// Issue #57: a drag on the only screenshot does not shove it off center. The padding stays equal.
    @Test func aDragOnTheDressedPictureKeepsItCentered() throws {
        let model = try makeModel()
        #expect(model.beginPictureMove(atCanvas: CGPoint(x: 100, y: 200)) == nil, "No backdrop, nothing to move")
        model.chooseBackdropGradient(BackdropPresets.gradients[0].id)
        let move = try #require(model.beginPictureMove(atCanvas: CGPoint(x: 100, y: 200)))
        model.movePicture(move, byCanvas: CGSize(width: 40, height: -30))
        #expect(model.document.backdrop?.offsetX == 0 && model.document.backdrop?.offsetY == 0)
    }

    /// Issue #57: reopening centers a picture the user did not resize, and keeps a place they made by resizing.
    @Test func reopeningCentersThePictureUnlessTheUserResizedIt() throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-onethumb-\(UUID().uuidString)", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let defaults = try #require(UserDefaults(suiteName: "OneThumbTests.\(UUID().uuidString)"))
        var parked = ShotDocument(source: SourceImage(RenderFixture.image(width: 200, height: 400)))
        parked.backdrop = Backdrop(fill: .solid(RGBA(0, 1, 0)))
        parked.backdrop?.offsetX = 0.8
        parked.backdrop?.offsetY = -0.4
        let centered = EditorModel(document: parked, recentID: UUID(), defaults: defaults, recents: recents)
        #expect(centered.document.backdrop?.offsetX == 0 && centered.document.backdrop?.offsetY == 0)

        parked.updateImage(parked.images[0].id) { $0.scale = 1.2 }
        let kept = EditorModel(document: parked, recentID: UUID(), defaults: defaults, recents: recents)
        #expect(kept.document.backdrop?.offsetX == 0.8 && kept.document.backdrop?.offsetY == -0.4)
    }

    @Test func aTapAwayLetsGoOfThePickedBox() throws {
        let model = try makeModel(words: [first])
        model.tapPicture(at: center(first))
        #expect(model.dockIsShown)
        model.tapPicture(at: bare)
        #expect(model.selection == nil && !model.dockIsShown)
        #expect(model.document.activeImage.redactions.count == 1, "The box stays")
    }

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

    @Test func aTapOnThePickedMarksToolPutsItsOptionsAway() throws {
        let model = try makeModel(words: [first])
        model.tapPicture(at: center(first))
        model.toggleInDock(.redact)
        #expect(model.selection == nil && model.panel == nil && model.trayTool == nil)
    }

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

    @Test func aTwoFingerTapOnAWordDoesNotHideIt() throws {
        let model = try makeModel(words: [first, second])
        model.hide(first)
        model.tapPicture(at: bare)
        model.tapPicture(at: center(second))
        #expect(model.document.activeImage.redactions.count == 2)
        model.undoByTwoFingerTap()
        #expect(model.document.activeImage.redactions.isEmpty)
    }

    @Test func aDoubleTapTakesBackTheWordItsFirstTapHid() throws {
        let model = try makeModel(words: [first])
        model.tapPicture(at: center(first))
        model.takeBackWordTap()
        #expect(model.document.activeImage.redactions.isEmpty && model.selection == nil)
        model.takeBackWordTap()
        #expect(!model.canUndo, "Nothing more is taken back")
    }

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

    /// The tray at rest offers the wallpapers too (issue #51), and a second one keeps the blur the first was given.
    @Test func aQuickWallpaperIsOneUndoStepAndKeepsItsBlur() throws {
        let model = try makeModel()
        model.chooseBackdropWallpaper("meadow")
        #expect(model.document.backdrop?.fill == .wallpaper(wallpaperID: "meadow", blur: 0) && model.panel == nil)
        model.undo()
        #expect(model.document.backdrop == nil && !model.canUndo)

        model.chooseBackdropWallpaper("meadow")
        model.apply { $0.backdrop?.fill = .wallpaper(wallpaperID: "meadow", blur: 0.4) }
        model.chooseBackdropWallpaper("sorbet")
        #expect(model.document.backdrop?.fill == .wallpaper(wallpaperID: "sorbet", blur: 0.4))
    }

    /// Issue #48: Add is the dock's seventh tool. A phone's dock cannot hold seven names, so it shows six tools and
    /// half of Add, which tells the row scrolls. A dock with room shows all seven, and six always share the row.
    @Test func theDockShowsHalfOfTheSeventhToolWhereSevenDoNotFit() {
        // Only the narrow row of seven scrolls. The others are a plain row, as before Add, so they stay centered.
        #expect(EditorTools.scrollingCellWidth(inRow: 351, count: 7) == 54)
        #expect(EditorTools.scrollingCellWidth(inRow: 432, count: 7) == nil)
        #expect(EditorTools.scrollingCellWidth(inRow: 312, count: 6) == nil)
        #expect(EditorTools.scrollingCellWidth(inRow: 0, count: 7) == nil)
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

    @Test func aHoldWhileAToolIsOpenStillOpensTheMenu() throws {
        let model = try makeModel()
        model.toggleInDock(.draw)
        model.openHoldMenu(atCanvas: bare)
        #expect(model.panel == .draw)
        #expect(model.holdMenu?.items == [.arrow, .text, .pen, .hideArea, .crop])
    }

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

    @Test func aHiddenWordOffersNoCopy() throws {
        let model = try makeModel(words: [first])
        model.tapPicture(at: center(first))
        model.openHoldMenu(atCanvas: center(first))
        #expect(model.holdMenu?.items == [.arrow, .text, .pen, .hideArea, .crop])
    }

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

    @Test func anArrowFromTheMenuStaysOnTheCanvas() async throws {
        let model = try makeModel()
        model.openHoldMenu(atCanvas: CGPoint(x: 5, y: 395))
        await model.chooseFromHoldMenu(.arrow)
        let arrow = try #require(model.selectedArrow)
        #expect(arrow.end == PixelPoint(x: 5, y: 395))
        #expect(arrow.start == PixelPoint(x: 49, y: 351))
    }

    @Test func aNoteFromTheMenuIsTypedAtTheHeldSpot() async throws {
        let model = try makeModel()
        model.openHoldMenu(atCanvas: bare)
        await model.chooseFromHoldMenu(.text)
        let note = try #require(model.selectedText)
        #expect(note.center == PixelPoint(bare))
        #expect(model.document.activeImage.texts.count == 1, "Opening Text adds no second note")
        #expect(model.panel == .text && model.editingTextID == note.id && model.isEditingPlaceholder)
    }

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

    @Test func aTapOnAWordNamesTheBoxToFadeInto() throws {
        let model = try makeModel(words: [first])
        #expect(model.wordFade == nil)
        model.tapPicture(at: center(first))
        let box = try #require(model.selectedRedaction)
        #expect(model.wordFade == EditorModel.WordFade(id: box.id, rect: box.rect))
    }

    private let outside = CGPoint(x: -10, y: 200)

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

    @Test func aDoubleTapTakesTheBackdropTapBack() throws {
        let model = try makeModel()
        model.toggleInDock(.backdrop)
        model.foldDock()
        model.tapPicture(at: outside)
        #expect(model.panel == .backdrop)
        model.takeBackWordTap()
        #expect(model.panel == nil && !model.dockIsShown)
    }

    @Test func foldingTheDockPutsTheOpenToolAway() throws {
        let model = try makeModel()
        model.toggleInDock(.redact)
        model.foldDock()
        #expect(model.panel == nil && model.selection == nil && !model.dockIsShown)
    }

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

    /// `pixelsPerPoint` is canvas pixels per screen point, divided by `Placement.scale` when the mark is tested. At
    /// scale 1 the finger still reaches `lineReach` image pixels. A resized screenshot's scale is larger, so the same
    /// canvas reach covers fewer image pixels. One screenshot ignores its own scale, so the resize uses two.
    @Test func aHoldReachesFourteenImagePixelsAtScaleOneAndFewerWhenResized() throws {
        let model = try makeModel()
        let stroke = Stroke(points: [PixelPoint(x: 20, y: 100), PixelPoint(x: 180, y: 100)], width: 0)
        model.apply { $0.activeImage.strokes = [stroke] }
        let id = model.document.activeImageID
        let placement = try #require(Layout.composition(for: model.document).placement(of: id))
        #expect(abs(placement.scale - 1) < 1e-9, "One screenshot is laid out at scale 1")

        func held(_ imagePoint: CGPoint, pixelsPerPoint: Double) throws -> UUID? {
            model.closeHoldMenu()
            let placed = try #require(Layout.composition(for: model.document).placement(of: id))
            model.openHoldMenu(atCanvas: placed.canvasPoint(of: imagePoint), pixelsPerPoint: pixelsPerPoint)
            return model.holdMenu?.mark
        }

        #expect(try held(CGPoint(x: 100, y: 114), pixelsPerPoint: 1) == stroke.id, "14 image pixels is lineReach")
        #expect(try held(CGPoint(x: 100, y: 116), pixelsPerPoint: 1) == nil, "16 image pixels is past lineReach")
        #expect(try held(CGPoint(x: 100, y: 102), pixelsPerPoint: 0) == nil, "A reach of 0 misses off the ink")

        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-onethumb-\(UUID().uuidString)", directoryHint: .isDirectory)
        let defaults = try #require(UserDefaults(suiteName: "OneThumbTests.\(UUID().uuidString)"))
        let backdrop = Backdrop(
            padding: 1, shadow: 0, innerRadius: 0, aspect: .square, fill: .solid(RGBA(0, 1, 0, 1)))
        var images = [
            ShotImage(source: SourceImage(RenderFixture.image(width: 100, height: 100))),
            ShotImage(source: SourceImage(RenderFixture.image(width: 100, height: 100))),
        ]
        let resizedStroke = Stroke(points: [PixelPoint(x: 10, y: 50), PixelPoint(x: 90, y: 50)], width: 0)
        images[1].strokes = [resizedStroke]
        images[1].scale = 2
        let resized = EditorModel(
            document: ShotDocument(images: images, backdrop: backdrop, arrangement: Arrangement(gap: 0)),
            recentID: UUID(), defaults: defaults,
            recents: RecentStore(
                directory: root.appending(path: "Recents"),
                photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops"))))
        resized.activateImage(images[1].id)
        let grown = try #require(Layout.composition(for: resized.document).placement(of: images[1].id))
        #expect(grown.scale > 1.5, "Resizing changed Placement.scale to \(grown.scale)")
        let reduced = Double(EditorModel.lineReach) / grown.scale

        func heldResized(_ imagePoint: CGPoint, pixelsPerPoint: Double) throws -> UUID? {
            resized.closeHoldMenu()
            let placed = try #require(Layout.composition(for: resized.document).placement(of: images[1].id))
            resized.openHoldMenu(atCanvas: placed.canvasPoint(of: imagePoint), pixelsPerPoint: pixelsPerPoint)
            return resized.holdMenu?.mark
        }

        // Inside the reduced reach, and between that reach and an unscaled reach of 14, so the far point misses only
        // because the reach was divided by the scale.
        let near = CGPoint(x: 50, y: 50 + reduced / 2)
        let far = CGPoint(x: 50, y: 50 + reduced + 2)
        #expect(try heldResized(near, pixelsPerPoint: 1) == resizedStroke.id)
        #expect(try heldResized(far, pixelsPerPoint: 1) == nil)
    }

    /// Low memory is an extension with some free memory under the budget. Zero is iOS reporting none, not low, and the
    /// app itself is never low.
    @Test func lowMemoryIsOnlyAnExtensionUnderTheBudget() {
        let budget = EditorModel.lowMemoryBytes
        #expect(!EditorModel.memoryIsLow(availableBytes: 0, inExtension: true))
        #expect(EditorModel.memoryIsLow(availableBytes: budget - 1, inExtension: true))
        #expect(!EditorModel.memoryIsLow(availableBytes: budget, inExtension: true))
        #expect(!EditorModel.memoryIsLow(availableBytes: budget - 1, inExtension: false))
    }

    @Test func aTapOnAScreenshotOfSeveralOpensTheirTray() throws {
        let model = try makeSeveral()
        #expect(!model.showsScreenshots && !model.showsDock)
        model.tapPicture(at: CGPoint(x: 20, y: 20))
        #expect(model.showsScreenshots && model.showsDock && model.panel == nil)
        model.tapPicture(at: CGPoint(x: 30, y: 40))
        #expect(model.showsScreenshots, "A second tap keeps the screenshots open")
        model.toggleScreenshots()
        #expect(!model.showsScreenshots)
    }

    /// The screenshots in TestFlight are full of words. A tap asks for the list, not a hidden word.
    /// Hide still hides one.
    @Test func aTapOnAWordOfSeveralOpensTheirTray() throws {
        let model = try makeSeveral()
        let word = PixelRect(x: 10, y: 20, width: 40, height: 16)
        model.rememberWords([word], in: model.document.activeImageID)
        model.tapPicture(at: CGPoint(x: 30, y: 28))
        #expect(model.document.activeImage.redactions.isEmpty, "The word stays")
        #expect(model.showsScreenshots && model.panel == nil && model.selection == nil)

        model.open(.redact)
        model.tapPicture(at: CGPoint(x: 30, y: 28))
        #expect(model.document.activeImage.redactions.count == 1, "Hide still hides the word")
        #expect(model.trayTool == .redact)
    }

    @Test func aTapOnAnArrowOpensArrow() throws {
        let model = try makeModel()
        let arrow = model.beginArrow(at: PixelPoint(x: 30, y: 40))
        model.endGesture()
        #expect(model.panel == nil)
        model.tapMark(arrow.id)
        #expect(model.panel == .arrow && model.selectedArrowID == arrow.id && model.trayTool == .arrow)
    }

    @Test func aTapOnALineOpensDrawAndANoteOpensTextWithoutTyping() throws {
        let model = try makeModel()
        model.addStroke([PixelPoint(x: 10, y: 10), PixelPoint(x: 80, y: 10)])
        let stroke = try #require(model.document.activeImage.strokes.last)
        model.tapMark(stroke.id)
        #expect(model.panel == .draw && model.selection == .stroke(stroke.id))

        let note = model.addText(at: PixelPoint(x: 40, y: 80))
        model.selectText(nil)
        model.tapMark(note.id)
        #expect(model.panel == .text && model.selectedTextID == note.id)
        #expect(model.editingTextID == nil, "The first tap opens Text and leaves the keyboard down")
        model.tapMark(note.id)
        #expect(model.editingTextID == note.id, "The next tap types in the note")
    }

    /// Issue #73: Same size is on by default, so Align changed nothing. Aligning lets each screenshot keep its size
    /// and, on a backdrop, moves the row up, down, or back to the middle.
    @Test func aligningARowMovesItAndTurnsOffSameSize() throws {
        let model = try makeSeveral()
        model.chooseBackdropGradient(BackdropPresets.gradients[0].id)
        let before = Layout.composition(for: model.document).group.minY
        model.setAlignment(.start)
        #expect(model.document.arrangement.align == .start)
        #expect(!model.document.arrangement.matchSizes)
        #expect(model.document.backdrop?.offsetY == -1)
        #expect(Layout.composition(for: model.document).group.minY < before)
        model.undo()
        #expect(model.document.arrangement.align == .center && model.document.arrangement.matchSizes)
        #expect(model.document.backdrop?.offsetY == 0)
    }

    private func makeSeveral() throws -> EditorModel {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-onethumb-\(UUID().uuidString)", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let defaults = try #require(UserDefaults(suiteName: "OneThumbTests.\(UUID().uuidString)"))
        return EditorModel(
            sources: [
                SourceImage(RenderFixture.image(width: 120, height: 240)),
                SourceImage(RenderFixture.image(width: 120, height: 100)),
            ], defaults: defaults, recents: recents)
    }

    /// Copy words took a slice a third of the picture wide, which cut a chat or a receipt off at its sides. It takes
    /// whole lines now, and no more of them than the slice reached.
    @Test func copyWordsTakesWholeLinesOfTheParagraphHeld() {
        let crop = PixelRect(x: 0, y: 0, width: 300, height: 600)
        func line(_ y: Int) -> [PixelRect] {
            [
                PixelRect(x: 10, y: y, width: 30, height: 20), PixelRect(x: 50, y: y, width: 40, height: 20),
                PixelRect(x: 220, y: y, width: 60, height: 20),
            ]
        }
        func area(_ point: CGPoint, _ words: [PixelRect], in crop: PixelRect) -> PixelRect {
            let area = EditorModel.copyArea(around: point, words: words, crop: crop)
            #expect(crop.cgRect.contains(area.text.cgRect) && crop.cgRect.contains(area.codes.cgRect))
            #expect(area.codes.width == crop.width / 3 && area.codes.height == crop.height / 6)
            return area.text
        }

        let slice = PixelRect(x: 100, y: 250, width: 100, height: 100)
        #expect(area(CGPoint(x: 150, y: 300), [], in: crop) == slice, "No words known: the part around the finger")

        // Lines 8 apart are a paragraph. The next one, 40 further down, is another.
        let page = line(300) + line(328) + line(356) + line(416)
        let held = area(CGPoint(x: 70, y: 310), page, in: crop)
        #expect(held.x < 10 && held.x + held.width > 280, "Whole lines, past the slice on both sides")
        #expect(held.y < 300 && held.y + held.height > 348, "The next line of the paragraph is in reach")
        #expect(held.y + held.height < 416, "The next paragraph is not copied")

        let long = (0..<12).flatMap { line(100 + 28 * $0) }
        let part = area(CGPoint(x: 70, y: 278), long, in: crop)
        #expect(part.y > 200 && part.y + part.height < 360, "A long list is not copied whole")

        let moved = PixelRect(x: 40, y: 80, width: 300, height: 600)
        let outside = [PixelRect(x: 0, y: 0, width: 10, height: 10)]
        #expect(
            area(CGPoint(x: 190, y: 380), outside, in: moved) == PixelRect(x: 140, y: 330, width: 100, height: 100),
            "A word outside the crop is not in the picture")
    }

    @Test func aHoldAtTheEndOfALineCopiesItsStart() async throws {
        let image = Fixtures.text(
            ["Hello Shott team", "Mail Jane tomorrow"], width: 1100, height: 320, fontSize: 64)
        let defaults = try #require(UserDefaults(suiteName: "OneThumbTests.\(UUID().uuidString)"))
        let model = EditorModel(source: SourceImage(image), defaults: defaults)
        await model.readWords()
        let last = try #require(model.tappableWords().filter { $0.y < 110 }.max { $0.x < $1.x })
        await model.copyText(atCanvas: center(last))
        let text = model.recognized?.text ?? ""
        #expect(text.contains("Hello") && text.contains("team"), "Copied \(text)")
    }
}
