import CoreGraphics
import Foundation
import Testing
@testable import Shott

@MainActor
struct EditorModelTests {
    private func makeSource(width: Int = 40, height: Int = 80) throws -> SourceImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return SourceImage(try #require(context.makeImage()))
    }

    private func makeRecents() -> RecentStore {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-editor-\(UUID().uuidString)", directoryHint: .isDirectory)
        return RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
    }

    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "EditorModelTests.\(UUID().uuidString)"))
    }

    @Test func aSliderDragIsOneUndoStep() throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults())
        model.open(.backdrop)
        let before = try #require(model.document.backdrop).shadow

        model.beginGesture()
        for shadow in [0.2, 0.5, 0.9] {
            model.apply { $0.backdrop?.shadow = shadow }
        }
        #expect(model.document.backdrop?.shadow == 0.9)
        model.endGesture()

        model.undo()
        #expect(model.document.backdrop?.shadow == before)
        model.undo()
        #expect(model.document.backdrop == nil)
        #expect(!model.canUndo)
        model.redo()
        model.redo()
        #expect(model.document.backdrop?.shadow == 0.9)
    }

    /// The bar shows the tools in the order the owner chose: the look first, then the three marks, then Hide, Crop
    /// last.
    @Test func theBarListsBackdropDrawArrowTextHideThenCrop() {
        #expect(EditorTool.allCases == [.backdrop, .draw, .arrow, .text, .redact, .crop])
    }

    @Test func aTapOnTheOpenToolClosesIt() throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults())
        model.toggle(.crop)
        #expect(model.panel == .crop)
        model.toggle(.draw)
        #expect(model.panel == .draw, "A tap on another tool swaps the panel in one tap")
        model.toggle(.draw)
        #expect(model.panel == nil)
    }

    /// Issue #27: the bar marks each tool the edit already uses, so each one has to follow its own part of the
    /// document, and stop when Undo takes that part away.
    @Test func aToolIsInUseOnlyWhileTheEditHasItsWork() throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults())
        func inUse() -> [EditorTool] { EditorTool.allCases.filter(model.isInUse) }
        #expect(inUse() == [])

        model.open(.backdrop)
        #expect(inUse() == [.backdrop])
        model.undo()

        model.setCropAspect(.square)
        #expect(inUse() == [.crop])
        model.undo()

        model.rotateClockwise()
        #expect(inUse() == [.crop])
        model.undo()

        model.apply {
            $0.activeImage.redactions = [Redaction(rect: PixelRect(x: 1, y: 1, width: 10, height: 10), style: .blur)]
        }
        #expect(inUse() == [.redact])
        model.undo()

        // Arrows have their own tool, so an arrow alone does not mark Draw.
        model.apply { $0.activeImage.arrows = [Arrow(start: PixelPoint(x: 2, y: 2), end: PixelPoint(x: 30, y: 60))] }
        #expect(inUse() == [.arrow])
        model.undo()

        model.apply { $0.activeImage.strokes = [Stroke(points: [PixelPoint(x: 2, y: 2), PixelPoint(x: 30, y: 60)])] }
        #expect(inUse() == [.draw], "Draw is in use for a line")
        model.undo()

        model.apply {
            $0.activeImage.strokes = [Stroke(points: [PixelPoint(x: 2, y: 2), PixelPoint(x: 30, y: 60)])]
            $0.activeImage.arrows = [Arrow(start: PixelPoint(x: 2, y: 2), end: PixelPoint(x: 30, y: 60))]
        }
        #expect(inUse() == [.draw, .arrow], "A line and an arrow mark two tools")
        model.undo()

        model.apply { $0.activeImage.texts = [TextNote(string: "Hi", center: PixelPoint(x: 20, y: 20))] }
        #expect(inUse() == [.text])
        model.undo()
        #expect(inUse() == [])
    }

    @Test func aNewScreenshotOpensWithTheLastBackdropPicked() throws {
        let defaults = try makeDefaults()
        let first = EditorModel(source: try makeSource(), defaults: defaults)
        #expect(first.document.backdrop == nil)

        first.open(.backdrop)
        #expect(
            EditorModel(source: try makeSource(), defaults: defaults).document.backdrop == nil,
            "Opening the panel only shows the shipped backdrop; nothing is picked yet")

        first.apply {
            $0.backdrop?.padding = 0.12
            $0.backdrop?.shadow = 0.7
            $0.backdrop?.aspect = .square
            $0.backdrop?.fill = .solid(RGBA(1, 0, 0))
        }

        let next = EditorModel(source: try makeSource(), defaults: defaults)
        #expect(next.document.backdrop == first.document.backdrop)
        #expect(!next.canUndo)

        next.apply { $0.backdrop?.fill = .wallpaper(wallpaperID: "dune", blur: 0.3) }
        let third = EditorModel(source: try makeSource(), defaults: defaults)
        #expect(third.document.backdrop?.fill == .wallpaper(wallpaperID: "dune", blur: 0.3))
        #expect(third.document.backdrop?.padding == 0.12, "The settings are remembered with the fill")
    }

    @Test func aSliderDragIsRememberedWhenItEnds() throws {
        let defaults = try makeDefaults()
        let model = EditorModel(source: try makeSource(), defaults: defaults)
        model.open(.backdrop)
        model.beginGesture()
        model.apply { $0.backdrop?.shadow = 0.9 }
        model.endGesture()

        #expect(EditorModel.lastBackdrop(in: defaults)?.shadow == 0.9)
    }

    @Test func theDragPositionIsNotRemembered() throws {
        let defaults = try makeDefaults()
        let model = EditorModel(source: try makeSource(), defaults: defaults)
        model.open(.backdrop)
        model.apply {
            $0.backdrop?.fill = .solid(RGBA(0, 1, 0))
            $0.backdrop?.offsetX = 0.5
            $0.backdrop?.offsetY = -0.5
        }
        let remembered = try #require(EditorModel.lastBackdrop(in: defaults))
        #expect(remembered.fill == .solid(RGBA(0, 1, 0)))
        #expect(remembered.offsetX == 0 && remembered.offsetY == 0, "A moved screenshot stays with its own edit")
    }

    /// Issue #38: the inset stays with its edit, so a new screenshot opens with inset 0 and the other remembered fields.
    @Test func theInsetIsNotRemembered() throws {
        let defaults = try makeDefaults()
        let model = EditorModel(source: try makeSource(), defaults: defaults)
        model.open(.backdrop)
        model.apply {
            $0.backdrop?.fill = .solid(RGBA(0, 1, 0))
            $0.backdrop?.shadow = 0.9
            $0.backdrop?.inset = 0.6
        }
        let next = EditorModel(source: try makeSource(), defaults: defaults)
        #expect(next.document.backdrop?.inset == 0)
        #expect(next.document.backdrop?.fill == .solid(RGBA(0, 1, 0)))
        #expect(next.document.backdrop?.shadow == 0.9)
    }

    @Test func removingTheBackdropIsRememberedUntilOneIsPickedAgain() throws {
        let defaults = try makeDefaults()
        let model = EditorModel(source: try makeSource(), defaults: defaults)
        model.open(.backdrop)
        model.apply { $0.backdrop?.fill = .solid(RGBA(0, 1, 0)) }
        #expect(EditorModel(source: try makeSource(), defaults: defaults).document.backdrop != nil)

        model.removeBackdrop()
        let bare = EditorModel(source: try makeSource(), defaults: defaults)
        #expect(bare.document.backdrop == nil, "A new screenshot opens with no backdrop after Remove")

        bare.open(.backdrop)
        #expect(bare.document.backdrop != nil, "The panel still applies a backdrop when it opens")
        #expect(
            EditorModel(source: try makeSource(), defaults: defaults).document.backdrop == nil,
            "Opening the panel alone picks nothing")

        bare.apply { $0.backdrop?.fill = .solid(RGBA(1, 0, 0)) }
        let again = EditorModel(source: try makeSource(), defaults: defaults)
        #expect(again.document.backdrop?.fill == .solid(RGBA(1, 0, 0)), "Picking one again is remembered")
    }

    @Test func undoingRemoveRemembersTheBackdropAgain() throws {
        let defaults = try makeDefaults()
        let model = EditorModel(source: try makeSource(), defaults: defaults)
        model.open(.backdrop)
        model.apply { $0.backdrop?.fill = .solid(RGBA(0, 1, 0)) }
        model.removeBackdrop()
        model.undo()
        let next = EditorModel(source: try makeSource(), defaults: defaults)
        #expect(next.document.backdrop?.fill == .solid(RGBA(0, 1, 0)))
    }

    @Test func aRecentKeepsItsOwnBackdrop() throws {
        let defaults = try makeDefaults()
        let own = Backdrop(padding: 0.2, fill: .solid(RGBA(0, 0, 1)))
        let recent = EditorModel(source: try makeSource(), defaults: defaults)
        recent.apply { $0.backdrop = own }

        let picker = EditorModel(source: try makeSource(), defaults: defaults)
        picker.open(.backdrop)
        picker.apply { $0.backdrop?.fill = .solid(RGBA(1, 0, 0)) }

        let reopened = EditorModel(
            document: recent.document, recentID: UUID(), defaults: defaults, recents: makeRecents())
        #expect(reopened.document.backdrop == own)
        #expect(EditorModel.lastBackdrop(in: defaults)?.fill == .solid(RGBA(1, 0, 0)))
        let noBackdrop = EditorModel(
            document: ShotDocument(source: try makeSource(), backdrop: nil), recentID: UUID(), defaults: defaults,
            recents: makeRecents())
        #expect(noBackdrop.document.backdrop == nil, "A Recent without a backdrop does not gain the remembered one")
    }

    @Test func theRememberedPhotoIsNotEvicted() throws {
        let defaults = try makeDefaults()
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-remembered-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PhotoBackdropStore(directory: root)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let image = try #require(
            CGContext(
                data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage())
        let jpeg = try Exporter.jpegData(image)
        let kept = try store.add(jpeg)

        let model = EditorModel(source: try makeSource(), defaults: defaults)
        model.open(.backdrop)
        model.apply { $0.backdrop?.fill = .photo(photoID: kept, blur: 0.2) }
        #expect(EditorModel.defaultPhotoIDs(in: defaults) == [kept])

        for _ in 0..<(PhotoBackdropStore.limit + 2) {
            try store.add(jpeg, keeping: EditorModel.defaultPhotoIDs(in: defaults))
        }
        #expect(store.hasPhoto(kept))
        #expect(store.list().count == PhotoBackdropStore.limit)
    }

    private func tinyJPEG() throws -> Data {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = CGContext(
            data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        return try Exporter.jpegData(#require(context?.makeImage()))
    }

    @Test func deletingTheRememberedPhotoForgetsItButKeepsTheSliders() throws {
        let defaults = try makeDefaults()
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-delete-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PhotoBackdropStore(directory: root)
        let doomed = try store.add(tinyJPEG())
        let other = try store.add(tinyJPEG())

        let model = EditorModel(source: try makeSource(), defaults: defaults)
        model.open(.backdrop)
        model.apply {
            $0.backdrop?.shadow = 0.9
            $0.backdrop?.fill = .photo(photoID: doomed, blur: 0.2)
        }
        #expect(EditorModel.defaultPhotoIDs(in: defaults) == [doomed])

        let second = EditorModel(source: try makeSource(), defaults: defaults)
        second.open(.backdrop)
        second.apply { $0.backdrop?.fill = .photo(photoID: other, blur: 0) }
        #expect(EditorModel.defaultPhotoIDs(in: defaults) == [other])
        try second.deleteBackdropPhoto(doomed, from: store)
        #expect(second.document.backdrop?.fill == .photo(photoID: other, blur: 0))
        #expect(EditorModel.defaultPhotoIDs(in: defaults) == [other], "a photo the remembered backdrop does not name")

        // A change, so the pick is remembered again; the same fill twice would be no edit at all.
        model.apply { $0.backdrop?.fill = .photo(photoID: doomed, blur: 0.3) }
        #expect(EditorModel.defaultPhotoIDs(in: defaults) == [doomed])
        try model.deleteBackdropPhoto(doomed, from: store)

        #expect(!store.hasPhoto(doomed) && store.hasPhoto(other))
        #expect(EditorModel.defaultPhotoIDs(in: defaults).isEmpty)
        let remembered = try #require(EditorModel.lastBackdrop(in: defaults))
        #expect(remembered.fill == Backdrop().fill)
        #expect(remembered.shadow == 0.9)
    }

    @Test func deletingThePhotoOfTheOpenEditAppliesTheDefaultFillAsOneUndoStep() throws {
        let defaults = try makeDefaults()
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-delete-open-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PhotoBackdropStore(directory: root)
        let id = try store.add(tinyJPEG())
        let model = EditorModel(source: try makeSource(), defaults: defaults)
        model.open(.backdrop)
        model.apply { $0.backdrop?.fill = .photo(photoID: id, blur: 0.4) }

        try model.deleteBackdropPhoto(id, from: store)

        #expect(model.document.backdrop?.fill == Backdrop().fill)
        model.undo()
        #expect(model.document.backdrop?.fill == .photo(photoID: id, blur: 0.4))
        #expect(!store.hasPhoto(id))
    }

    @Test func removingTheBackdropShrinksOutputAndCanBeUndone() throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults())
        model.open(.backdrop)
        let padded = model.outputSize
        #expect(padded.width > 40)

        model.removeBackdrop()
        #expect(model.outputSize == PixelSize(width: 40, height: 80))
        #expect(model.panel == nil)

        model.undo()
        #expect(model.outputSize == padded)
    }

    @Test func choosingACropAspectCropsTheOutput() throws {
        let model = EditorModel(source: try makeSource(width: 100, height: 200), defaults: try makeDefaults())
        model.open(.crop)
        model.setCropAspect(.square)
        model.panel = nil
        #expect(model.outputSize == PixelSize(width: 100, height: 100))

        model.resetCrop()
        #expect(model.outputSize == PixelSize(width: 100, height: 200))
    }

    /// Undo takes the crop back to the whole picture. The 1:1 chip stayed lit and the next drag stayed locked to a
    /// square the picture no longer had.
    @Test func undoingACropAspectFreesTheCrop() throws {
        let model = EditorModel(source: try makeSource(width: 100, height: 200), defaults: try makeDefaults())
        model.open(.crop)
        model.setCropAspect(.square)
        #expect(model.cropAspect == .square)
        model.undo()
        #expect(!model.isCropped)
        #expect(model.cropAspect == .free)
    }

    @Test func newBoxesBlurTextByDefault() throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        #expect(model.redactStyle == .blur)
        #expect(model.redactScope == .text)
    }

    @Test func aTextBoxWithNoWordsCoversTheWholeBox() async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        await model.redact(PixelRect(x: 4, y: 4, width: 20, height: 20))
        #expect(model.selectedRedaction?.target == .area)
        #expect(model.selectedRedaction?.style == .blur)
        #expect(model.notice != nil)
    }

    @Test func aBoxSwitchesStyleAsOneUndoStepAndTheChoiceIsRemembered() async throws {
        let defaults = try makeDefaults()
        let model = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        await model.chooseRedactScope(.area)
        await model.redact(PixelRect(x: 4, y: 4, width: 20, height: 20))
        #expect(model.selectedRedaction?.style == .blur)

        model.chooseRedactStyle(.erase)
        #expect(model.selectedRedaction?.style == .erase)
        #expect(model.document.activeImage.redactions.count == 1)

        model.undo()
        #expect(model.document.activeImage.redactions.first?.style == .blur)

        let next = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        #expect(next.redactStyle == .erase)
        #expect(next.redactScope == .area)
    }

    @Test func newBoxesUseGrayBarsAndAPickedColorRecolorsTheBoxAndIsRemembered() async throws {
        let defaults = try makeDefaults()
        let model = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        #expect(model.redactTint == .gray)
        await model.chooseRedactScope(.area)
        await model.redact(PixelRect(x: 4, y: 4, width: 20, height: 20))
        #expect(model.selectedRedaction?.tint == .gray)

        model.chooseRedactTint(.coral)
        #expect(model.selectedRedaction?.tint == .coral)
        model.undo()
        #expect(model.document.activeImage.redactions.first?.tint == .gray, "A color change is one undo step")

        let next = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        #expect(next.redactTint == .coral)
    }

    @Test func aCustomColorRecolorsTheBoxAndIsRemembered() async throws {
        let defaults = try makeDefaults()
        let model = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        await model.chooseRedactScope(.area)
        await model.redact(PixelRect(x: 4, y: 4, width: 20, height: 20))

        model.chooseRedactTint(.custom(rgb: 0x902CF5))
        #expect(model.selectedRedaction?.tint == .custom(rgb: 0x902CF5))

        let next = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        #expect(next.redactTint == .custom(rgb: 0x902CF5))
    }

    @Test func theBoxButtonAddsAPickedBoxInsideTheImage() async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        await model.addRedactionBox()
        let box = try #require(model.selectedRedaction)
        let crop = model.document.activeImage.crop
        #expect(box.rect.x >= crop.x && box.rect.y >= crop.y)
        #expect(box.rect.x + box.rect.width <= crop.x + crop.width)
        #expect(box.rect.y + box.rect.height <= crop.y + crop.height)
        model.deleteSelectedRedaction()
        #expect(model.document.activeImage.redactions.isEmpty)
    }

    @Test func eachAddedBoxSitsOffsetFromThePreviousOne() async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        await model.chooseRedactScope(.area)
        await model.addRedactionBox()
        await model.addRedactionBox()
        await model.addRedactionBox()
        let rects = model.document.activeImage.redactions.map(\.rect)
        #expect(rects.count == 3)
        #expect(Set(rects).count == 3, "No two boxes cover the same pixels")

        let step = 2  // 4% of the image's short side (40 px), rounded to whole pixels
        for (previous, next) in zip(rects, rects.dropFirst()) {
            #expect(next.x - previous.x == step && next.y - previous.y == step)
            #expect(next.width == previous.width && next.height == previous.height)
        }
        let crop = model.document.activeImage.crop
        for rect in rects {
            #expect(rect.x >= crop.x && rect.y >= crop.y)
            #expect(rect.x + rect.width <= crop.x + crop.width && rect.y + rect.height <= crop.y + crop.height)
        }
        #expect(model.document.activeImage.redactions.count == 3)
    }

    @Test func aTextBoxAddedOverAnotherTextBoxIsOffsetToo() async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        await model.chooseRedactScope(.text)
        await model.addRedactionBox()
        await model.addRedactionBox()
        let drawn = model.document.activeImage.redactions.map { $0.drawn ?? $0.rect }
        #expect(drawn.count == 2 && drawn[0] != drawn[1])
    }

    @Test func aQuarterTurnMovesTheBoxWithThePicture() async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        await model.chooseRedactScope(.area)
        let box = PixelRect(x: 0, y: 0, width: 10, height: 4)
        await model.redact(box)
        #expect(model.selectedRedaction?.strength == 1)

        model.rotateClockwise()
        #expect(model.document.activeImage.quarters == 1)
        #expect(model.document.activeImage.orientedSize == PixelSize(width: 80, height: 40))
        #expect(model.document.activeImage.crop == PixelRect(x: 0, y: 0, width: 80, height: 40))
        #expect(model.selectedRedaction?.rect == PixelRect(x: 76, y: 0, width: 4, height: 10))

        model.rotateClockwise()
        model.rotateClockwise()
        model.rotateClockwise()
        #expect(model.document.activeImage.quarters == 0)
        #expect(model.selectedRedaction?.rect == box)
        #expect(model.document.activeImage.crop == PixelRect(x: 0, y: 0, width: 40, height: 80))
    }

    @Test func aBlurStrengthChangeIsOneUndoStepAndIsRemembered() async throws {
        let defaults = try makeDefaults()
        let model = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        #expect(model.redactStrength == 1)
        await model.chooseRedactScope(.area)
        await model.redact(PixelRect(x: 4, y: 4, width: 20, height: 20))
        model.chooseRedactStrength(0.4)
        #expect(model.selectedRedaction?.strength == 0.4)
        model.undo()
        #expect(model.document.activeImage.redactions.first?.strength == 1)
        let next = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        #expect(next.redactStrength == 0.4)
    }

    /// Issue #17: a tap on the style a box already has steps its strength, soft, middle, strong and around again, so
    /// the level of a blur changes from the blur button itself. Each tap is one undo step. A style with no strength
    /// ignores the second tap, and a switch to another style keeps the strength.
    @Test func aTapOnThePickedBlurStepsItsStrength() async throws {
        let defaults = try makeDefaults()
        let model = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        await model.chooseRedactScope(.area)
        await model.redact(PixelRect(x: 4, y: 4, width: 20, height: 20))
        #expect(model.selectedRedaction?.style == .blur)
        #expect(model.selectedRedaction?.strength == 1)

        model.chooseRedactStyle(.blur)
        #expect(model.selectedRedaction?.strength == 0, "After the strongest comes the softest")
        model.chooseRedactStyle(.blur)
        #expect(model.selectedRedaction?.strength == 0.5)
        #expect(model.selectedRedaction?.style == .blur)

        model.chooseRedactStyle(.pixelate)
        #expect(model.selectedRedaction?.style == .pixelate)
        #expect(model.selectedRedaction?.strength == 0.5, "Another style keeps the strength")
        model.chooseRedactStyle(.pixelate)
        #expect(model.selectedRedaction?.strength == 1)

        model.chooseRedactStyle(.solid)
        model.chooseRedactStyle(.solid)
        #expect(model.selectedRedaction?.strength == 1, "Redact has no strength to step")

        let next = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        #expect(next.redactStrength == 1, "The stepped strength is remembered for new boxes")

        model.undo()
        model.undo()
        #expect(model.document.activeImage.redactions.first?.style == .pixelate)
        #expect(model.document.activeImage.redactions.first?.strength == 0.5, "One tap is one undo step")
    }

    @Test func theStrengthStepsGoUpThenAround() {
        #expect(EditorModel.nextStrength(after: 0) == 0.5)
        #expect(EditorModel.nextStrength(after: 0.3) == 0.5)
        #expect(EditorModel.nextStrength(after: 0.5) == 1)
        #expect(EditorModel.nextStrength(after: 1) == 0)
    }

    /// A drag that starts while Vision reads the words of the last move opens its own draft. The earlier look must not
    /// commit it, or one drag turns into many undo steps.
    @Test func aDragDuringTheLookAfterAMoveKeepsItsOwnDraft() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 96)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        await model.redact(PixelRect(x: 0, y: 0, width: 900, height: 300))
        guard case .text? = model.selectedRedaction?.target else { return }
        let first = PixelRect(x: 0, y: 10, width: 900, height: 280)
        let second = PixelRect(x: 0, y: 20, width: 900, height: 260)

        model.beginReshape()
        model.reshapeSelectedRedaction(first)
        let pending = Task { @MainActor in await model.finishReshape() }
        while !model.isPlacing { await Task.yield() }
        model.beginReshape()
        model.reshapeSelectedRedaction(second)
        await pending.value
        #expect(model.isReshaping, "The second drag is still open")
        #expect(model.selectedRedaction?.rect == second)

        model.endGesture()
        model.undo()
        #expect(model.selectedRedaction?.rect == first, "The second drag was one undo step")
    }

    @Test func movingABoxIsOneUndoStep() async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        await model.chooseRedactScope(.area)
        let start = PixelRect(x: 4, y: 4, width: 20, height: 20)
        await model.redact(start)

        model.beginReshape()
        for x in [6, 8, 10] {
            model.reshapeSelectedRedaction(PixelRect(x: x, y: 4, width: 20, height: 20))
        }
        #expect(model.isReshaping, "The box's bar hides while the box moves")
        await model.finishReshape()
        #expect(!model.isReshaping)
        #expect(model.selectedRedaction?.rect == PixelRect(x: 10, y: 4, width: 20, height: 20))

        model.undo()
        #expect(model.document.activeImage.redactions.first?.rect == start)
    }

    /// The box's bar holds the strength slider. A drag on the slider edits in a draft, as a move does, and used to
    /// count as one: the bar hid as soon as the slider moved, so the slider could not be dragged.
    @Test func draggingTheStrengthSliderKeepsTheBoxBar() async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        await model.chooseRedactScope(.area)
        await model.redact(PixelRect(x: 4, y: 4, width: 20, height: 20))

        model.beginGesture()
        model.chooseRedactStrength(0.4)
        #expect(!model.isReshaping)
        model.endGesture()
        #expect(model.selectedRedaction?.strength == 0.4)
    }

    @Test func aBoxStaysPickedWhileHideOpensAndAfterItCloses() async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        #expect(model.drawsOnImage)
        await model.redact(PixelRect(x: 4, y: 4, width: 20, height: 20))
        model.panel = .redact
        #expect(model.selectedRedaction != nil)
        model.panel = nil
        #expect(model.selectedRedaction != nil, "Done leaves the box picked so its bar comes back")
        model.panel = .crop
        #expect(model.selectedRedaction == nil, "Another tool clears the pick")
    }

    /// The share extension and the app are two processes over one Recent folder. An edit kept in the extension must be
    /// listed by the app's store, and a later save of the same edit updates it instead of adding a second.
    @Test func anEditKeptInOneProcessShowsInTheOther() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-shared-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        func store() -> RecentStore {
            RecentStore(
                directory: root.appending(path: "Recents"),
                photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        }
        let defaults = try makeDefaults()
        let inExtension = EditorModel(source: try makeSource(), defaults: defaults, recents: store())
        inExtension.apply { $0.backdrop = Backdrop() }
        #expect(await inExtension.saveToRecents())
        #expect(await inExtension.saveToRecents())

        let listed = await store().list()
        #expect(listed.count == 1)
        #expect(listed.first?.id == inExtension.recentID)
    }

    @Test func switchingKeepsTheEditAndOpensTheChosenOne() async throws {
        let recents = makeRecents()
        let defaults = try makeDefaults()
        let first = EditorModel(source: try makeSource(), defaults: defaults, recents: recents)
        first.apply { $0.backdrop = Backdrop() }
        #expect(await first.saveToRecents())
        let firstID = try #require(first.recentID)

        let second = EditorModel(source: try makeSource(width: 40, height: 30), defaults: defaults, recents: recents)
        // A new edit opens with the remembered backdrop, so a turn is what makes it worth keeping.
        second.rotateClockwise()
        await second.reloadRecentEdits()
        #expect(second.hasOtherRecentEdits)

        let next = try #require(openedModel(await second.switched(to: firstID)))
        #expect(next.recentID == firstID)
        #expect(next.document.backdrop != nil)
        let secondID = try #require(second.recentID)
        #expect(secondID != firstID)
        #expect(await recents.list().count == 2)

        let back = try #require(openedModel(await next.switched(to: secondID)))
        #expect(back.recentID == secondID)
    }

    @Test func theOpenEditAloneDoesNotOfferAStack() async throws {
        let recents = makeRecents()
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: recents)
        model.apply { $0.backdrop = Backdrop() }
        #expect(await model.saveToRecents())
        await model.reloadRecentEdits()
        #expect(!model.hasOtherRecentEdits)
        let ownID = try #require(model.recentID)
        guard case .missing = await model.switched(to: ownID) else {
            Issue.record("The open edit is not another Recent")
            return
        }
    }

    @Test func leavingKeepsAnEditWithChangesAndWritesItOnce() async throws {
        let recents = makeRecents()
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: recents)
        #expect(await model.keepEdits())
        #expect(await recents.list().isEmpty, "Nothing was changed, so nothing is kept")

        model.apply { $0.backdrop = Backdrop() }
        #expect(await model.keepEdits())
        let first = try #require(await recents.list().first)
        #expect(await model.keepEdits())
        let edits = await recents.list()
        #expect(edits.count == 1)
        #expect(edits.first?.updatedAt == first.updatedAt, "The same edit is not written again")

        model.apply { $0.backdrop?.padding = 0.9 }
        #expect(await model.keepEdits())
        let id = try #require(model.recentID)
        #expect(try await recents.load(id).backdrop?.padding == 0.9)
    }

    /// A first box enters the history only after Vision places it. Back right after the drag found nothing to keep and
    /// left the edit behind without it.
    @Test func leavingWhileABoxIsBeingPlacedKeepsTheBox() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 72)
        let recents = makeRecents()
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: recents)
        let placing = Task { await model.redact(PixelRect(x: 0, y: 0, width: 900, height: 300)) }
        for _ in 0..<100_000 where !model.isPlacing { await Task.yield() }
        #expect(model.isPlacing)
        #expect(!model.canUndo, "The box is not in the history yet")

        #expect(await model.keepEdits())
        await placing.value
        let edits = await recents.list()
        #expect(edits.count == 1)
        let id = try #require(model.recentID)
        #expect(try await recents.load(id).activeImage.redactions.count == 1)
    }

    @Test func copyingAnUntouchedScreenshotKeepsItInRecent() async throws {
        let recents = makeRecents()
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: recents)
        #expect(await model.saveToRecents())
        #expect(await recents.list().count == 1)
        #expect(model.recentID != nil)
    }

    @Test func leavingAfterWorkThatAddedNothingKeepsNothing() async throws {
        let recents = makeRecents()
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: recents)
        let placing = Task { await model.chooseRedactScope(.area) }
        for _ in 0..<100_000 where !model.isPlacing { await Task.yield() }
        #expect(await model.keepEdits())
        await placing.value
        #expect(await recents.list().isEmpty)
        #expect(model.recentID == nil)
    }

    // MARK: Settings

    @Test func copyOnlyCopiesAndGoesHomeUntilSettingsSayOtherwise() throws {
        let defaults = try makeDefaults()
        #expect(!EditorModel.copySavesToPhotos(in: defaults))
        #expect(!EditorModel.copyKeepsEditing(in: defaults))
        defaults.set(true, forKey: SettingKey.copySaves)
        defaults.set(true, forKey: SettingKey.copyStays)
        #expect(EditorModel.copySavesToPhotos(in: defaults))
        #expect(EditorModel.copyKeepsEditing(in: defaults))
    }

    @Test func resetStartsTheNextEditorLikeANewInstall() async throws {
        let defaults = try makeDefaults()
        let model = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        model.apply { $0.backdrop = Backdrop() }
        #expect(EditorModel.lastBackdrop(in: defaults) != nil)
        model.removeBackdrop()
        #expect(EditorModel(source: try makeSource(), defaults: defaults).document.backdrop == nil)
        model.chooseRedactStyle(.erase)
        await model.chooseRedactScope(.area)
        model.chooseRedactTint(.custom(rgb: 0x902CF5))
        model.chooseRedactStrength(0.4)
        for key in [SettingKey.copySaves, SettingKey.copyStays, SettingKey.drawHint, SettingKey.backdropMarksHint] {
            defaults.set(true, forKey: key)
        }
        defaults.set(false, forKey: SettingKey.autoHide)

        EditorModel.resetChoices(in: defaults)

        let next = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        #expect(next.document.backdrop == nil, "No remembered backdrop")
        #expect(EditorModel.lastBackdrop(in: defaults) == nil)
        #expect(!defaults.bool(forKey: SettingKey.noBackdrop), "Reset clears a remembered Remove")
        next.open(.backdrop)
        #expect(next.document.backdrop == Backdrop(), "The panel opens with the shipped backdrop again")
        #expect(next.redactStyle == .blur)
        #expect(next.redactScope == .text)
        #expect(next.redactTint == .gray)
        #expect(next.redactStrength == 1)
        #expect(EditorModel.autoHides(in: defaults))
        #expect(!EditorModel.copySavesToPhotos(in: defaults))
        #expect(!EditorModel.copyKeepsEditing(in: defaults))
        #expect(!defaults.bool(forKey: SettingKey.drawHint), "The first-run hint shows again")
        #expect(!defaults.bool(forKey: SettingKey.backdropMarksHint), "The backdrop hint shows again")
    }

    // MARK: Auto-hide and fitted boxes

    @Test func autoHideIsOnUntilTurnedOff() throws {
        let defaults = try makeDefaults()
        #expect(EditorModel.autoHides(in: defaults))
        defaults.set(false, forKey: SettingKey.autoHide)
        #expect(!EditorModel.autoHides(in: defaults))
    }

    @Test func privateDetailsAreHiddenAsOneUndoStepAndNotTwice() async throws {
        let image = Fixtures.text(
            ["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        #expect(await model.hidePrivateDetails() == 1)
        let box = try #require(model.document.activeImage.redactions.first)
        #expect(box.style == .blur)
        guard case .text(let words) = box.target else { Issue.record("Expected a text box"); return }
        #expect(words.count == 1)
        #expect(box.rect.y > 320 / 3, "The box sits on the email line")
        #expect(model.notice != nil)
        #expect(model.selectedRedactionID == nil, "Auto-hidden boxes are not picked")

        #expect(await model.hidePrivateDetails() == 0, "A detail already hidden is not boxed again")
        #expect(model.document.activeImage.redactions.count == 1)

        model.undo()
        #expect(model.document.activeImage.redactions.isEmpty)
        #expect(!model.canUndo)
    }

    @Test func nothingPrivateLeavesTheEditUntouched() async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        #expect(await model.hidePrivateDetails() == 0)
        #expect(!model.canUndo)
        #expect(model.notice == nil, "Opening says nothing when nothing was found")
        #expect(await model.hidePrivateDetails(reportsNone: true) == 0)
        #expect(model.notice != nil, "The wand says when it found nothing")
        #expect(!model.isScanning)
    }

    @Test func aTextBoxFitsTheWordsItHides() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 72)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        let drawn = PixelRect(x: 0, y: 0, width: 900, height: 300)
        await model.redact(drawn)
        let box = try #require(model.selectedRedaction)
        guard case .text(let words) = box.target else { Issue.record("Expected a text box"); return }
        #expect(box.rect == Redactor.outline(of: words, in: PixelSize(width: 900, height: 300)))
        #expect(box.rect.height < drawn.height / 2, "The outline hugs the line, not the whole drawn box")
    }

    /// A turn made while Vision reads must not drop what it finds. The detail stayed visible with no word said, and
    /// Copy stopped waiting for the scan.
    @Test func aTurnDuringTheScanStillHidesTheDetail() async throws {
        let image = Fixtures.text(
            ["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)
        let still = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        #expect(await still.hidePrivateDetails() == 1)
        still.rotateClockwise()
        let expected = try #require(still.document.activeImage.redactions.first)

        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        let scan = Task { await model.hidePrivateDetails() }
        for _ in 0..<100_000 where !model.isScanning { await Task.yield() }
        #expect(model.isScanning)
        model.rotateClockwise()
        #expect(await scan.value == 1)
        let box = try #require(model.document.activeImage.redactions.first)
        #expect(box.rect == expected.rect, "The box lands where a box hidden before the turn would be")
        #expect(box.target == expected.target)
    }

    /// Crop can be open while the look for private details is still running. Cancel used to put back the edit from
    /// before the look landed, which took its boxes away.
    @Test func cancelInCropKeepsWhatShottHidWhileCropping() async throws {
        let image = Fixtures.text(
            ["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        model.open(.crop)
        #expect(await model.hidePrivateDetails() == 1)
        let box = try #require(model.document.activeImage.redactions.first)
        model.rotateClockwise()
        model.cancelCrop()
        #expect(model.document.activeImage.quarters == 0, "Cancel still takes the turn back")
        #expect(model.document.activeImage.redactions == [box])
    }

    /// The look can land while a drag or a note being typed is open. Its boxes used to join that step, so one Undo of
    /// the drag showed the private detail again.
    @Test func undoingADragOpenWhenTheLookLandsKeepsTheBoxes() async throws {
        let image = Fixtures.text(
            ["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        model.beginGesture()
        model.apply { $0.backdrop = Backdrop() }
        #expect(await model.hidePrivateDetails() == 1)
        model.endGesture()

        model.undo()
        #expect(model.document.backdrop == nil, "Undo takes the drag back")
        #expect(model.document.activeImage.redactions.count == 1, "and leaves what Shott hid")
    }

    /// A moved text box reads the words of its new place after the move is already a step. Undo and Redo before the
    /// answer used to bring the box back with the old place's words, so the new place showed.
    @Test func aMoveRedoneBeforeItsWordsAreReadHidesTheWholeBox() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 600, fontSize: 96)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        await model.redact(PixelRect(x: 0, y: 0, width: 900, height: 600))
        guard case .text? = model.selectedRedaction?.target else { return }
        let moved = PixelRect(x: 0, y: 300, width: 900, height: 280)

        model.beginReshape()
        model.reshapeSelectedRedaction(moved)
        let pending = Task { @MainActor in await model.finishReshape() }
        for _ in 0..<100_000 where !model.isPlacing { await Task.yield() }
        #expect(model.isPlacing)
        model.undo()
        model.redo()
        await pending.value

        let box = try #require(model.document.activeImage.redactions.first)
        #expect(box.rect == moved)
        #expect(box.hides(moved))
    }

    /// Copy, Back or the app going to the background ends a drag before the move's own end can run. The box used to be
    /// kept with the words of its old place, and switching it to Area put it back there.
    @Test func aMoveEndedEarlyHidesTheWholeBox() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 600, fontSize: 96)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        await model.redact(PixelRect(x: 0, y: 0, width: 900, height: 600))
        guard case .text? = model.selectedRedaction?.target else { return }
        let found = try #require(model.selectedRedaction)
        let moved = PixelRect(x: 0, y: 300, width: 900, height: 280)

        model.beginReshape()
        model.reshapeSelectedRedaction(moved)
        model.reshapeSelectedRedaction(found.rect)
        #expect(model.selectedRedaction == found, "A drag back to where it started keeps its words")
        await model.finishReshape()
        #expect(model.selectedRedaction == found, "And releasing there does not read them again")
        model.beginReshape()
        model.reshapeSelectedRedaction(moved)
        model.endGesture()

        let box = try #require(model.document.activeImage.redactions.first)
        #expect(box.rect == moved)
        #expect(box.hides(moved))
        await model.chooseRedactScope(.area)
        #expect(model.document.activeImage.redactions.first?.rect == moved)
    }

    /// The look can land while a text box is dragged over a detail. That box hides its whole outline only until the
    /// drag ends, so the detail still gets a box of its own.
    @Test func aBoxDraggedOverADetailAsTheLookLandsDoesNotStandInForIt() async throws {
        let image = Fixtures.text(
            ["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        await model.redact(PixelRect(x: 0, y: 0, width: 1100, height: 100))
        guard case .text? = model.selectedRedaction?.target else { return }

        model.beginReshape()
        model.reshapeSelectedRedaction(PixelRect(x: 0, y: 0, width: 1100, height: 320))
        #expect(await model.hidePrivateDetails() == 1)
        model.endGesture()
        #expect(model.document.activeImage.redactions.count == 2)
    }

    @Test(arguments: [true, false])
    func aBoxDraggedOffADetailAsTheLookLandsDoesNotStandInForIt(movedFirst: Bool) async throws {
        let image = Fixtures.text(
            ["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        await model.redact(PixelRect(x: 0, y: 100, width: 1100, height: 220))
        #expect(model.selectedRedaction != nil)
        let away = PixelRect(x: 0, y: 0, width: 1100, height: 100)

        model.beginReshape()
        if movedFirst { model.reshapeSelectedRedaction(away) }
        #expect(await model.hidePrivateDetails() == 1)
        model.reshapeSelectedRedaction(away)
        model.endGesture()
        #expect(model.document.activeImage.redactions.count == 2)
    }

    /// A save in the middle, then Undo back to the start, left Recent with the later step. Here that step has no box,
    /// so sharing the edit from Home sent what the editor still hid.
    @Test func leavingAfterUndoingASavedStepKeepsWhatIsOnScreen() async throws {
        let recents = makeRecents()
        var document = ShotDocument(source: try makeSource())
        document.activeImage.redactions = [Redaction(rect: PixelRect(x: 4, y: 4, width: 20, height: 20), style: .solid)]
        let id = try await recents.save(document, id: nil).id
        let model = EditorModel(
            document: try await recents.load(id), recentID: id, defaults: try makeDefaults(), recents: recents)

        model.apply { $0.activeImage.redactions = [] }
        #expect(await model.saveToRecents())
        model.undo()
        #expect(!model.canUndo)
        #expect(await model.keepEdits())

        #expect(try await recents.load(id).activeImage.redactions.count == 1)
    }

    @Test func eachLoopReportsHowManyStepsItTook() async throws {
        let analyticsDefaults = try makeDefaults()
        analyticsDefaults.set(true, forKey: Analytics.optOutKey)
        analyticsDefaults.set(Analytics.consentVersion, forKey: SettingKey.analyticsConsentVersion)
        let analytics = Analytics(defaults: analyticsDefaults, isActive: true)
        let model = EditorModel(
            source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents(), analytics: analytics)

        model.open(.backdrop)
        model.apply { $0.backdrop?.padding = 0.3 }
        model.open(.redact)
        await model.redact(PixelRect(x: 2, y: 2, width: 20, height: 20))
        model.trackExport(.copy)
        model.trackExport(.copy)
        _ = model.trackClosed()

        let exports = analytics.queue.filter { $0.name == .exported }.map { $0.properties["taps"] }
        #expect(
            exports == ["5", "1"], "Two opens, a change, a box and the export, then an export with nothing between")
        #expect(analytics.queue.last?.properties["taps"] == "0")
    }

    @Test func theNoteTheTextToolOpensWithIsNotATap() async throws {
        let analyticsDefaults = try makeDefaults()
        analyticsDefaults.set(true, forKey: Analytics.optOutKey)
        analyticsDefaults.set(Analytics.consentVersion, forKey: SettingKey.analyticsConsentVersion)
        let analytics = Analytics(defaults: analyticsDefaults, isActive: true)
        let model = EditorModel(
            source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents(), analytics: analytics)
        model.open(.text)
        #expect(model.document.activeImage.texts.count == 1)
        model.trackExport(.copy)
        #expect(analytics.queue.filter { $0.name == .exported }.map { $0.properties["taps"] } == ["2"])
    }

    /// A line Vision misses stays visible inside a text box, so a box that found far less than was drawn says so.
    @Test func aTextBoxThatFoundLittleSaysSo() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 72)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        await model.redact(PixelRect(x: 0, y: 0, width: 900, height: 300))
        let found = try #require(model.selectedRedaction).rect
        #expect(model.notice?.message.contains("Area") == true, "The box shrank to the words and said so")
        await model.chooseRedactScope(.area)
        let whole = PixelRect(x: 0, y: 0, width: 900, height: 300)
        let box = try #require(model.selectedRedaction)
        #expect(!EditorModel.isSparse(box.rect, in: whole), "The advice works: Area now hides the whole drawn box")

        let tight = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        await tight.redact(found)
        #expect(tight.notice == nil, "A box drawn on the words it found has nothing to warn about")
    }

    @Test func areaHidesTheBoxTheUserDrewNotTheShrunkenOutline() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 72)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        let drawn = PixelRect(x: 0, y: 0, width: 900, height: 300)
        await model.redact(drawn)
        let text = try #require(model.selectedRedaction)
        guard case .text = text.target else { Issue.record("Expected a text box"); return }
        #expect(text.rect != drawn)
        #expect(text.drawn == drawn)

        await model.chooseRedactScope(.area)
        let area = try #require(model.selectedRedaction)
        #expect(area.rect == drawn)
        #expect(area.target == .area)
        #expect(area.drawn == nil)

        await model.chooseRedactScope(.text)
        #expect(model.selectedRedaction?.rect == text.rect, "Back to Text finds the same words in the same area")
        await model.chooseRedactScope(.area)
        #expect(model.selectedRedaction?.rect == drawn, "Text and Area back and forth never shrink the box")
    }

    @Test func sparseCoverageIsMeasuredByArea() {
        let drawn = PixelRect(x: 0, y: 0, width: 100, height: 100)
        #expect(EditorModel.isSparse(PixelRect(x: 10, y: 10, width: 40, height: 20), in: drawn))
        #expect(!EditorModel.isSparse(PixelRect(x: 0, y: 0, width: 100, height: 40), in: drawn))
    }

    /// Copying text copies what the picture shows. It read the original pixels, so a copy put the emails and numbers
    /// that auto-hide had just hidden on the clipboard, where Universal Clipboard can carry them on.
    @Test func copyingTextLeavesOutWhatABoxHides() async throws {
        let image = Fixtures.text(
            ["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        let whole = PixelRect(x: 0, y: 0, width: 1100, height: 320)
        await model.recognize(whole)
        #expect(model.recognized?.text.contains("jane@example.com") == true, "The fixture is readable")

        #expect(await model.hidePrivateDetails() == 1)
        await model.recognize(whole)
        let text = model.recognized?.text ?? ""
        #expect(text.contains("Hello"))
        #expect(!text.contains("jane@") && !text.contains("example.com"), "What a box hides is not copied")
    }

    @Test func copyingWithNoBoxesReadsEverything() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 72)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        await model.recognize(PixelRect(x: 0, y: 0, width: 900, height: 300))
        #expect(model.recognized?.text.contains("Shott") == true)
    }

    /// A Copy right after a drag used to export before Vision placed the box, so the picture left with the words
    /// the user had just boxed.
    @Test func anExportFailureNamesItsRealCause() {
        #expect(ExportError(RedactorError.unreadablePixels) == .redactionFailed)
        #expect(ExportError(ExporterError.encodingFailed) == .imageFailed)
        #expect(ExportError.imageFailed.message == "Couldn't make the image. Try again.")
        #expect(ExportError.redactionFailed.message.contains("redacted"))
    }

    @Test func anExportRightAfterDrawingABoxHidesIt() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 72)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        let whole = PixelRect(x: 0, y: 0, width: 900, height: 300)
        let placing = Task { await model.redact(whole) }
        for _ in 0..<100_000 where !model.isPlacing { await Task.yield() }
        #expect(model.isPlacing)

        let png = try await model.exportPNG()
        await placing.value
        #expect(model.document.activeImage.redactions.count == 1)
        let finished = try Exporter.pngData(Renderer.render(model.document))
        #expect(png == finished, "The export has the box burned in")
    }

    /// A turn while Vision reads a drawn box must not leave the box on the pixels of the old frame: the words it was
    /// drawn over would show beside it in the export.
    @Test func aTurnDuringAPlacementKeepsTheBoxOnItsWords() async throws {
        let image = Fixtures.text(["Mail jane@example.com"], width: 900, height: 300, fontSize: 72)
        let whole = PixelRect(x: 0, y: 0, width: 900, height: 300)

        let still = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        await still.redact(whole)
        let before = try #require(still.document.activeImage.redactions.last)

        // The same box, with the picture turned while Vision reads.
        let turned = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        let placing = Task { await turned.redact(whole) }
        // pendingSelection is set before Vision runs, so the turn is made while the box is being placed.
        for _ in 0..<100_000 where turned.pendingSelection == nil { await Task.yield() }
        #expect(turned.pendingSelection != nil)
        turned.rotateClockwise()
        await placing.value

        let after = try #require(turned.document.activeImage.redactions.last)
        #expect(turned.document.activeImage.orientedSize == PixelSize(width: 300, height: 900))
        let expected = Orientation.rotateCW(before.rect, in: PixelSize(width: 900, height: 300))
        #expect(
            after.rect.cgRect.contains(CGPoint(x: expected.cgRect.midX, y: expected.cgRect.midY)),
            "The box is where the words are after the turn, not in the old frame")
    }

    @Test func aFailedRecentSaveIsReported() async throws {
        let unusable = RecentStore(directory: URL(fileURLWithPath: "/dev/null/recents"))
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: unusable)
        model.apply { $0.backdrop = Backdrop() }
        #expect(await model.saveToRecents() == false)
    }

    /// Copy takes the picture without waiting for Recent, so both must still hold the same edit, a drag left open
    /// included, and a full disk must not stop the copy.
    @Test func copyExportsAndKeepsTheSameEdit() async throws {
        let recents = makeRecents()
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: recents)
        model.beginGesture()
        model.applyCoalesced { $0.backdrop = Backdrop(padding: 0.4) }
        let copied = try await model.exportAndKeep()
        #expect(await copied.keeping.value)
        #expect(copied.png == (try Exporter.pngData(Renderer.render(model.document))))
        let kept = try await recents.load(try #require(model.recentID))
        #expect(kept.backdrop == model.document.backdrop && kept.backdrop?.padding == 0.4)

        let unusable = RecentStore(directory: URL(fileURLWithPath: "/dev/null/recents"))
        let full = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: unusable)
        let unkept = try await full.exportAndKeep()
        #expect(!unkept.png.isEmpty)
        #expect(await unkept.keeping.value == false)
    }

    /// Leaving the editor while Vision looks for private details kept the edit without the boxes it was about to add,
    /// and a reopened Recent is never scanned again.
    @Test func aSaveDuringTheScanKeepsWhatItHides() async throws {
        let image = Fixtures.text(
            ["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)
        let recents = makeRecents()
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: recents)
        let scan = Task { await model.hidePrivateDetails() }
        for _ in 0..<100_000 where !model.isScanning { await Task.yield() }
        #expect(model.isScanning)
        model.apply { $0.backdrop = Backdrop() }

        #expect(await model.keepEdits())
        #expect(await scan.value == 1)
        let kept = try await recents.load(try #require(model.recentID))
        #expect(kept.activeImage.redactions.count == 1)
    }

    /// Back from the share extension or the shortcut, before the user has changed anything, used to see no undo step
    /// and leave nothing in Recent. The details Vision was about to hide are the edit.
    @Test func leavingWhilePrivateDetailsAreBeingReadKeepsThem() async throws {
        let image = Fixtures.text(
            ["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)
        let recents = makeRecents()
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: recents)
        let scan = Task { await model.hidePrivateDetails() }
        for _ in 0..<100_000 where !model.isScanning { await Task.yield() }
        #expect(model.isScanning)
        #expect(!model.canUndo)

        #expect(await model.keepEdits())
        #expect(await scan.value == 1)
        let kept = try await recents.load(try #require(model.recentID))
        #expect(kept.activeImage.redactions.count == 1)
    }

    /// A custom color shares one undo step only after a short pause. Leaving before that pause used to see no step
    /// and keep nothing.
    @Test func leavingCommitsAColorBeforeItSettles() async throws {
        let recents = makeRecents()
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: recents)
        let color = RGBA(0.2, 0.4, 0.6, 1)
        model.applyCoalesced { $0.backdrop = Backdrop(fill: .solid(color)) }
        #expect(!model.canUndo, "The color is still a draft")

        #expect(await model.keepEdits())
        #expect(model.canUndo)
        let kept = try await recents.load(try #require(model.recentID))
        #expect(kept.backdrop?.fill == .solid(color))
    }

    /// An untouched screenshot, with no draft and no scan, still leaves nothing in Recent.
    @Test func leavingAnUntouchedScreenshotWritesNothing() async throws {
        let recents = makeRecents()
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: recents)
        #expect(!model.canUndo && !model.isGesturing && !model.hasPendingScans && !model.isPlacing)
        #expect(await model.keepEdits())
        #expect(model.recentID == nil)
        #expect(await recents.list().isEmpty)
    }

    /// A full disk must not swap the open edit for another Recent.
    @Test func aFailedKeepDoesNotOpenAnotherRecent() async throws {
        let unusable = RecentStore(directory: URL(fileURLWithPath: "/dev/null/recents"))
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: unusable)
        model.apply { $0.backdrop = Backdrop() }
        guard case .notKept = await model.switched(to: UUID()) else {
            Issue.record("A failed keep must not open another edit")
            return
        }
        #expect(model.document.backdrop != nil)
    }

    /// A duplicate is its own marks, and it asks for its own words. The original's words are not handed to it.
    @Test func aDuplicateAsksForItsOwnWordsAndMarkIDs() async throws {
        let defaults = try makeDefaults()
        defaults.set(false, forKey: SettingKey.autoHide)
        let model = EditorModel(source: try makeSource(), defaults: defaults, recents: makeRecents())
        let redaction = Redaction(rect: PixelRect(x: 1, y: 1, width: 4, height: 4), style: .solid)
        let stroke = Stroke(points: [PixelPoint(x: 2, y: 2), PixelPoint(x: 12, y: 8)])
        let arrow = Arrow(start: PixelPoint(x: 1, y: 20), end: PixelPoint(x: 30, y: 40))
        let note = TextNote(string: "Hi", center: PixelPoint(x: 16, y: 50))
        model.apply {
            $0.activeImage.redactions = [redaction]
            $0.activeImage.strokes = [stroke]
            $0.activeImage.arrows = [arrow]
            $0.activeImage.texts = [note]
            $0.activeImage.bringToFront(note.id)
        }
        let word = PixelRect(x: 20, y: 60, width: 8, height: 6)
        model.rememberWords([word], in: model.document.activeImage.id)
        let originalID = model.document.activeImage.id
        await model.duplicateImage(originalID)

        let original = try #require(model.document.images.first { $0.id == originalID })
        let copy = try #require(model.document.images.first { $0.id != originalID })
        #expect(markIDs(of: copy).isDisjoint(with: markIDs(of: original)))
        #expect(!copy.markOrder.isEmpty)
        #expect(Set(copy.markOrder).isDisjoint(with: Set(original.markOrder)))
        #expect(copy.source === original.source)
        #expect(model.tappableWords(in: originalID) == [word])
        #expect(
            model.tappableWords(in: copy.id) != [word],
            "The original's words were not copied onto the new screenshot")
        #expect(model.askedForWords.contains(copy.id), "The new screenshot gets its own words pass")
        #expect(!model.askedForWords.contains(originalID))
    }

    @Test func aReopenedEditRestoresTheActiveScreenshot() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-active-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appending(path: "Recents", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: directory, photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        var doc = ShotDocument(images: [
            ShotImage(source: try makeSource()), ShotImage(source: try makeSource(width: 30, height: 50)),
        ])
        let active = doc.images[1].id
        doc.activate(active)
        let saved = try await recents.save(doc, id: nil)
        #expect(try await recents.load(saved.id).activeImageID == active)

        let encoded = try JSONEncoder().encode(doc.state)
        let decoded = try JSONDecoder().decode(DocumentState.self, from: encoded)
        #expect(decoded.activeImageID == active)
        let object = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(object["activeImageID"] as? String == active.uuidString)

        let url = directory.appending(path: "\(saved.id.uuidString)/document.json")
        var stored = try JSONDecoder().decode(StoredEdit.self, from: Data(contentsOf: url))
        stored.state.activeImageID = nil
        try JSONEncoder().encode(stored).write(to: url)
        let legacy = try JSONDecoder().decode(DocumentState.self, from: JSONEncoder().encode(stored.state))
        #expect(legacy.activeImageID == nil, "A payload without the key is the first screenshot")
        #expect(try await recents.load(saved.id).activeImageID == doc.images[0].id)
    }

    @Test func twoDeliversLeaveTheSecondImageQueued() throws {
        let inbox = IncomingImageInbox()
        let first = try makeSource().cgImage
        let second = try makeSource(width: 16, height: 16).cgImage
        inbox.deliver(first)
        inbox.deliver(second)
        let taken = try #require(inbox.take())
        #expect(taken.cgImage === first)
        #expect(inbox.pending.count == 1)
        #expect(inbox.next?.cgImage === second)
    }

    @Test func twoSavesAtOnceKeepOneRecent() async throws {
        let recents = makeRecents()
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: recents)
        model.apply { $0.backdrop = Backdrop() }
        async let first = model.saveToRecents()
        async let second = model.saveToRecents()
        let saved = await [first, second]
        #expect(saved == [true, true])
        #expect(await recents.list().count == 1)
    }

    /// A hold on the image copies the words under the finger with no tool open. Nothing took the "Copied" bar away
    /// then, so it stayed over the image until a tool was opened and closed.
    @Test func theCopiedBarLeavesByItself() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 72)
        let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
        model.recognizedLifetime = .milliseconds(50)
        await model.recognize(PixelRect(x: 0, y: 0, width: 900, height: 300))
        #expect(model.recognized != nil)
        // The bar leaves by itself after the lifetime; poll so a loaded runner does not flake.
        for _ in 0..<80 where model.recognized != nil { try? await Task.sleep(for: .milliseconds(25)) }
        #expect(model.recognized == nil)
    }

    @Test func anEditClosesOnce() throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        #expect(model.trackClosed())
        #expect(!model.trackClosed())
    }

    /// A hold on a tool plays a looping demo. With Reduce Motion it must hold still, on a frame that shows what
    /// the gesture does.
    @Test func theToolDemoHoldsStillWithReduceMotion() {
        let start = Date(timeIntervalSinceReferenceDate: 100)
        let later = start.addingTimeInterval(1)
        #expect(ToolCoach.demoPhase(at: start, isStill: true) == ToolCoach.demoPhase(at: later, isStill: true))
        #expect(ToolCoach.demoPhase(at: start, isStill: true) > 0.55, "Past the point where each demo shows its result")
        #expect(ToolCoach.demoPhase(at: start, isStill: false) != ToolCoach.demoPhase(at: later, isStill: false))
    }

    @Test func aSolidBoxTakesThePickedColor() async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        model.chooseRedactStyle(.solid)
        model.chooseRedactTint(.ink)
        await model.redact(PixelRect(x: 4, y: 4, width: 20, height: 20))
        #expect(model.selectedRedaction?.style == .solid)
        #expect(model.selectedRedaction?.tint == .ink)
        let png = try await model.exportPNG()
        #expect(!png.isEmpty)
    }

    /// Bug: drawing an arrow discarded the backdrop. The Arrow and Hide panels rendered the bare screenshot so a drag
    /// mapped straight to source pixels, so the backdrop vanished the moment either tool opened. Only Crop shows the
    /// whole bare source.
    @Test(arguments: [EditorTool.draw, .redact, .backdrop])
    func theBackdropStaysWhileAToolIsOpen(tool: EditorTool) async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        model.open(.backdrop)
        model.panel = nil
        let canvas = Layout.composition(for: model.document).size
        let withBackdrop = Double(canvas.width) / Double(canvas.height)
        #expect(abs(withBackdrop - 0.5) > 0.05, "The backdrop must change the shape, or this test proves nothing")

        model.open(tool)
        if tool == .draw { model.addArrow() }
        #expect(await previewAspect(of: model, matches: withBackdrop), "The \(tool) panel dropped the backdrop")
        model.panel = nil
        #expect(await previewAspect(of: model, matches: withBackdrop), "Done dropped the backdrop")
    }

    @Test func cropShowsTheWholeBareSource() async throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: makeRecents())
        model.open(.backdrop)
        model.open(.crop)
        #expect(await previewAspect(of: model, matches: 0.5), "The crop handles need the bare source")
    }

    /// Zoomed in, the preview is full size. A drag must not render the whole picture at full size on every move (a
    /// tall capture hitches and runs out of memory), so it renders at the gesture cap, and the full size comes back
    /// when the drag ends.
    @Test func aDragRendersTheZoomedPreviewAtTheGestureCap() async throws {
        let model = EditorModel(
            source: try makeSource(), defaults: try makeDefaults(), previewMaxPixel: nil, recents: makeRecents())
        model.previewGestureMaxPixel = 20
        model.open(.backdrop)
        model.panel = nil
        let full = max(model.outputSize.width, model.outputSize.height)
        #expect(full > 40, "The cap must be well under the full size, or this test proves nothing")
        #expect(await previewLongSide(of: model, is: full), "With no drag open the preview is full size")

        model.beginGesture()
        #expect(await previewLongSide(of: model, is: full), "A drag that changed nothing keeps the sharp picture")
        model.apply {
            let shadow = $0.backdrop?.shadow
            $0.backdrop?.shadow = shadow == 0.3 ? 0.6 : 0.3
        }
        #expect(await previewLongSide(of: model, is: 20), "A move of the drag renders at the cap")
        model.endGesture()
        #expect(await previewLongSide(of: model, is: full), "The full size comes back when the drag ends")
    }

    /// The shape `RecentStore` writes. The store's own type is private, and this test only clears `activeImageID`.
    private struct StoredEdit: Codable {
        var edit: RecentEdit
        var state: DocumentState
        var sourceSizes: [PixelSize]
    }

    private func openedModel(_ result: EditorModel.SwitchResult) -> EditorModel? {
        if case .opened(let model) = result { model } else { nil }
    }

    private func markIDs(of image: ShotImage) -> Set<UUID> {
        Set(
            image.redactions.map(\.id) + image.strokes.map(\.id) + image.arrows.map(\.id) + image.texts.map(\.id)
                + image.markOrder)
    }

    /// Waits for the render the last change started, then reads the preview's long side. Waiting on the render
    /// instead of a fixed sleep keeps the test fast and makes it fail only when the result is really wrong.
    private func previewLongSide(of model: EditorModel, is length: Int) async -> Bool {
        await model.renderIdle()
        guard let preview = model.preview else { return false }
        return max(preview.width, preview.height) == length
    }

    /// Waits for the render the last change started, then reads the preview's shape.
    private func previewAspect(of model: EditorModel, matches aspect: Double) async -> Bool {
        await model.renderIdle()
        guard let preview = model.preview else { return false }
        return abs(Double(preview.width) / Double(preview.height) - aspect) < 0.01
    }
}
