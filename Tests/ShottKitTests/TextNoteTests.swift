import CoreGraphics
import CoreText
import Foundation
import Testing
@testable import Shott

struct TextNoteModelTests {
    /// Recent edits are stored as JSON, so a note must come back exactly as it was saved.
    @Test func aNoteSurvivesTheRoundTripThroughJSON() throws {
        let note = TextNote(
            string: "Look here\nand here", center: PixelPoint(x: 12.5, y: 40), size: 0.7, rotation: -0.3,
            style: .highlight, font: .serif, align: .trailing, tint: .custom(rgb: 0x2C80F5))
        let state = ImageState(
            id: UUID(), crop: PixelRect(x: 0, y: 0, width: 100, height: 100), redactions: [], texts: [note])
        let decoded = try JSONDecoder().decode(ImageState.self, from: JSONEncoder().encode(state))
        #expect(decoded == state)
        #expect(decoded.texts.first?.id == note.id)
    }

    /// An edit kept in Recent before text existed has no `texts` key. It must still open, with none.
    @Test func anEditSavedBeforeTextOpensWithNone() throws {
        let old = #"{"crop":{"x":0,"y":0,"width":4,"height":2},"redactions":[],"quarters":1,"arrows":[]}"#
        let state = try JSONDecoder().decode(DocumentState.self, from: Data(old.utf8)).images[0]
        #expect(state.texts.isEmpty)
        #expect(state.quarters == 1)
    }

    @Test func aDocumentCarriesItsTextThroughItsState() {
        var document = RenderFixture.document()
        document.activeImage.texts = [TextNote(string: "Hi", center: PixelPoint(x: 30, y: 40))]
        let reopened = ShotImage(source: document.activeImage.source, state: document.activeImage.state)
        #expect(reopened.texts == document.activeImage.texts)
    }

    /// The slider spans 0...1, and a note can grow past it up to letters as tall as the picture.
    @Test func aNewNoteKeepsItsSizeInRange() {
        #expect(TextNote(string: "a", center: PixelPoint(x: 0, y: 0), size: 4).size == 4)
        #expect(TextNote(string: "a", center: PixelPoint(x: 0, y: 0), size: 400).size == TextNoteLayout.maxSize)
        #expect(TextNote(string: "a", center: PixelPoint(x: 0, y: 0), size: -1).size == 0)
    }

    /// A size above the slider's top comes back from a save exactly as it was.
    @Test func aSizeAboveTheSliderSurvivesTheRoundTrip() throws {
        let note = TextNote(string: "Big", center: PixelPoint(x: 40, y: 40), size: 3.25)
        let image = ImageState(
            id: UUID(), crop: PixelRect(x: 0, y: 0, width: 100, height: 100), redactions: [], texts: [note])
        let state = DocumentState(images: [image], backdrop: nil)
        let decoded = try JSONDecoder().decode(DocumentState.self, from: JSONEncoder().encode(state))
        #expect(decoded.images.first?.texts.first?.size == 3.25)
    }

    /// A quarter turn moves the center with the picture and keeps the words upright: `(x, y)` in a 100 by 200
    /// frame lands on `(200 - y, x)`, and the rotation stays as it was.
    @Test func aTurnMovesTheCenterAndKeepsTheWordsUpright() {
        let note = TextNote(string: "Hi", center: PixelPoint(x: 10, y: 20), rotation: 0.25)
        let turned = Orientation.rotateCW(note, in: PixelSize(width: 100, height: 200))
        #expect(turned.center == PixelPoint(x: 180, y: 10))
        #expect(turned.rotation == 0.25)
    }

    /// A Recent decoded smaller than it was saved moves its notes with the picture. The size is a share of the
    /// picture, so it needs no scaling.
    @Test func aNoteScalesWithASmallerDecode() {
        let note = TextNote(string: "Hi", center: PixelPoint(x: 20, y: 40))
        let state = ImageState(
            id: UUID(), crop: PixelRect(x: 0, y: 0, width: 200, height: 200), redactions: [], texts: [note])
        let scaled = RecentStore.scaled(
            state, from: PixelSize(width: 200, height: 200), to: PixelSize(width: 100, height: 100))
        #expect(scaled.texts[0].center == PixelPoint(x: 10, y: 20))
        #expect(scaled.texts[0].size == note.size)
    }

    @Test func onlyWhitespaceIsBlank() {
        #expect(TextNote(string: " \n ", center: PixelPoint(x: 0, y: 0)).isBlank)
        #expect(!TextNote(string: " a ", center: PixelPoint(x: 0, y: 0)).isBlank)
    }
}

struct TextNoteLayoutTests {
    private let shortSide = 1000.0

    /// The size slider and the corner handle both go through these, so one must undo the other.
    @Test func theFontSizeIsAShareOfTheShortSideAndMapsBack() {
        #expect(abs(TextNoteLayout.fontSize(0, shortSide: 1000) - 20) < 1e-9)
        #expect(abs(TextNoteLayout.fontSize(1, shortSide: 1000) - 120) < 1e-9)
        let size = TextNoteLayout.fontSize(0.35, shortSide: 1000)
        #expect(abs(TextNoteLayout.size(forFontSize: size, shortSide: 1000) - 0.35) < 1e-9)
        #expect(TextNoteLayout.size(forFontSize: 5000, shortSide: 1000) == TextNoteLayout.maxSize)
        #expect(abs(TextNoteLayout.fontSize(TextNoteLayout.maxSize, shortSide: 1000) - 1000) < 1e-9)
        let big = TextNoteLayout.fontSize(4, shortSide: 1000)
        #expect(abs(big - 420) < 1e-9, "A size above 1 keeps growing")
        #expect(abs(TextNoteLayout.size(forFontSize: big, shortSide: 1000) - 4) < 1e-9)
    }

    /// The largest size is where the turned box just fills the area, whichever side meets it first.
    @Test func theLargestSizeFillsTheArea() {
        let note = TextNote(string: "Look here", center: PixelPoint(x: 500, y: 500), rotation: 0.4)
        let area = CGSize(width: 800, height: 600)
        let grown = TextNote(
            id: note.id, string: note.string, center: note.center,
            size: TextNoteLayout.largestSize(of: note, fitting: area, shortSide: 1000), rotation: note.rotation)
        let bounds = TextNoteLayout(grown, shortSide: 1000).bounds
        #expect(bounds.width <= 801 && bounds.height <= 601)
        #expect(bounds.width > 797 || bounds.height > 597, "It stops where a side meets the picture")
    }

    @Test func theBoxIsCenteredOnTheNote() {
        let layout = TextNoteLayout(
            TextNote(string: "Look here", center: PixelPoint(x: 300, y: 200)), shortSide: shortSide)
        #expect(abs(layout.bounds.midX - 300) < 0.01)
        #expect(abs(layout.bounds.midY - 200) < 0.01)
        #expect(layout.box.width > layout.box.height, "One line of words is wider than it is tall")
    }

    @Test func eachLineAddsHeightAndTheLongestLineSetsTheWidth() {
        let one = TextNoteLayout(TextNote(string: "Look here", center: PixelPoint(x: 0, y: 0)), shortSide: shortSide)
        let two = TextNoteLayout(
            TextNote(string: "Look\nLook here", center: PixelPoint(x: 0, y: 0)), shortSide: shortSide)
        #expect(two.lines.count == 2)
        #expect(two.box.height > one.box.height * 1.6)
        #expect(abs(two.box.width - one.box.width) < 0.5)
    }

    @Test func alignmentLinesUpTheShortLine() {
        func origin(_ align: TextAlign) -> CGFloat {
            let note = TextNote(string: "Hi\nLook here", center: PixelPoint(x: 0, y: 0), align: align)
            return TextNoteLayout(note, shortSide: shortSide).lines[0].origin.x
        }
        #expect(origin(.leading) < origin(.center))
        #expect(origin(.center) < origin(.trailing))
    }

    /// A quarter turn stands a wide box on its end, and the hit test turns with it.
    @Test func theBoxTurnsWithTheNote() {
        let flat = TextNote(string: "Look here", center: PixelPoint(x: 500, y: 500))
        var standing = flat
        standing.rotation = .pi / 2
        let a = TextNoteLayout(flat, shortSide: shortSide)
        let b = TextNoteLayout(standing, shortSide: shortSide)
        #expect(abs(b.bounds.width - a.bounds.height) < 0.01)
        #expect(abs(b.bounds.height - a.bounds.width) < 0.01)
        let farAlong = CGPoint(x: 500 + a.box.width * 0.45, y: 500)
        #expect(a.contains(farAlong))
        #expect(!b.contains(farAlong))
        #expect(b.contains(CGPoint(x: 500, y: 500 + a.box.width * 0.45)))
    }

    @Test func anEmptyNoteStillHasABox() {
        let layout = TextNoteLayout(TextNote(string: "", center: PixelPoint(x: 50, y: 50)), shortSide: shortSide)
        #expect(layout.box.width > 0 && layout.box.height > 0)
    }

    /// Hand is Noteworthy, Apple's own, and every other font is a system design.
    @Test func eachFontIsAnAppleFont() {
        let hand = TextNoteLayout.font(.hand, size: 20)
        #expect(CTFontCopyPostScriptName(hand) as String == "Noteworthy-Bold")
        let names = Set(TextFont.allCases.map { CTFontCopyPostScriptName(TextNoteLayout.font($0, size: 20)) as String })
        #expect(names.count == TextFont.allCases.count, "Each font looks different")
    }
}

struct TextNoteRenderTests {
    private func makeDocument(_ notes: [TextNote] = []) -> ShotDocument {
        var document = RenderFixture.document(width: 400, height: 400)
        document.activeImage.texts = notes
        return document
    }

    private func note(_ style: TextStyle = .label, at center: PixelPoint = PixelPoint(x: 200, y: 200)) -> TextNote {
        TextNote(string: "Look", center: center, size: 0.6, style: style, tint: .blue)
    }

    private func changed(_ a: (r: Int, g: Int, b: Int, a: Int), _ b: (r: Int, g: Int, b: Int, a: Int)) -> Bool {
        abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b) > 24
    }

    /// The pixels a note changes, as the upright rectangle around them.
    private func inkBounds(_ grid: PixelGrid, against base: PixelGrid) -> CGRect? {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<grid.height {
            for x in 0..<grid.width where changed(grid.pixel(x, y), base.pixel(x, y)) {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// Every style draws, and only around its note: the layout's box, with room for the soft shadow, holds every
    /// changed pixel. The ink sits around the center, so words drawn mirrored or off their baseline would fail.
    @Test(arguments: TextStyle.allCases)
    func eachStyleDrawsInsideItsBox(_ style: TextStyle) throws {
        let base = PixelGrid(try Renderer.render(makeDocument()))
        let note = note(style)
        let grid = PixelGrid(try Renderer.render(makeDocument([note])))
        let ink = try #require(inkBounds(grid, against: base), "The \(style) note drew nothing")
        let layout = TextNoteLayout(note, shortSide: 400)
        let shadow = layout.fontSize * 0.6
        #expect(layout.bounds.insetBy(dx: -shadow, dy: -shadow).contains(ink))
        #expect(abs(ink.midX - 200) < layout.fontSize * 0.3)
        #expect(abs(ink.midY - 200) < layout.fontSize * 0.3)
        #expect(ink.width > layout.box.width * 0.6, "The words span the box")
    }

    /// Plain words have no pill, so their ink is the glyphs themselves: it fits the line, not a box of its own.
    @Test func plainWordsSitOnTheirLine() throws {
        let base = PixelGrid(try Renderer.render(makeDocument()))
        let note = note(.plain)
        let grid = PixelGrid(try Renderer.render(makeDocument([note])))
        let ink = try #require(inkBounds(grid, against: base))
        let layout = TextNoteLayout(note, shortSide: 400)
        #expect(ink.height < layout.fontSize * 2)
        #expect(ink.height > layout.fontSize * 0.5)
    }

    /// The label's words are ink or white, whichever reads on the tint.
    @Test func aLabelsWordsContrastWithItsPill() {
        #expect(ArrowRenderer.contrast(of: RedactTint.blue.rgb) == 0xFFFFFF)
        #expect(ArrowRenderer.contrast(of: RedactTint.white.rgb) == 0x1C1C1E)
        #expect(TextNoteRenderer.highlightInk(on: RedactTint.coral.rgb) == 0x1C1C1E)
        #expect(TextNoteRenderer.highlightInk(on: RedactTint.ink.rgb) == 0xFFFFFF)
    }

    /// The crop moves the note with the picture under it, and cuts what falls outside.
    @Test func aNoteIsShiftedAndClippedByTheCrop() throws {
        let note = note(at: PixelPoint(x: 300, y: 200))
        var cropped = makeDocument([note])
        cropped.activeImage.crop = PixelRect(x: 200, y: 0, width: 200, height: 400)
        var bare = makeDocument()
        bare.activeImage.crop = cropped.activeImage.crop
        let ink = try #require(
            inkBounds(PixelGrid(try Renderer.render(cropped)), against: PixelGrid(try Renderer.render(bare))))
        #expect(abs(ink.midX - 100) < 12, "The note at x 300 is at 100 in the crop")

        var outside = makeDocument([note])
        outside.activeImage.crop = PixelRect(x: 0, y: 0, width: 150, height: 400)
        var plain = makeDocument()
        plain.activeImage.crop = outside.activeImage.crop
        #expect(
            inkBounds(PixelGrid(try Renderer.render(outside)), against: PixelGrid(try Renderer.render(plain))) == nil,
            "A note wholly outside the crop leaves no trace")
    }

    /// A smaller render draws the note smaller in the same place, so the preview matches the export.
    @Test func aPreviewDrawsTheNoteAtItsScale() throws {
        let note = note()
        let full = try #require(
            inkBounds(
                PixelGrid(try Renderer.render(makeDocument([note]))),
                against: PixelGrid(try Renderer.render(makeDocument()))))
        let half = try #require(
            inkBounds(
                PixelGrid(try Renderer.render(makeDocument([note]), maxPixel: 200)),
                against: PixelGrid(try Renderer.render(makeDocument(), maxPixel: 200))))
        #expect(abs(half.width * 2 - full.width) < 8)
        #expect(abs(half.midX * 2 - full.midX) < 4)
    }

    /// A size above the slider's top draws, and draws bigger than the slider's top does.
    @Test func aSizeAboveTheSliderRenders() throws {
        let base = PixelGrid(try Renderer.render(makeDocument()))
        func ink(_ size: Double) throws -> CGRect {
            let note = TextNote(
                string: "Hi", center: PixelPoint(x: 200, y: 200), size: size, style: .plain, tint: .blue)
            let grid = PixelGrid(try Renderer.render(makeDocument([note])))
            return try #require(inkBounds(grid, against: base))
        }
        let top = try ink(1)
        let above = try ink(2)
        #expect(above.height > top.height * 1.5)
    }

    @Test func anEmptyNoteDrawsNothing() throws {
        let plain = RenderFixture.document(width: 200, height: 200)
        let image = try MarkRenderer.marked(
            plain.activeImage.source.cgImage, strokes: [], arrows: [],
            notes: [TextNote(string: "  ", center: PixelPoint(x: 100, y: 100))],
            crop: plain.activeImage.crop, shortSide: 200, size: PixelSize(width: 200, height: 200))
        #expect(image === plain.activeImage.source.cgImage, "With nothing to draw the pixels are not copied")
    }

    /// Text is drawn over arrows: where both cover a pixel, the note's pill wins.
    @Test func textIsDrawnOverArrows() throws {
        var document = makeDocument([note()])
        document.activeImage.arrows = [
            Arrow(start: PixelPoint(x: 120, y: 200), end: PixelPoint(x: 280, y: 200), width: 1, tint: .white)
        ]
        let grid = PixelGrid(try Renderer.render(document))
        let pill = TextNoteLayout(note(), shortSide: 400)
        let x = Int(200 + pill.box.minX + 4)
        let pixel = grid.pixel(x, 200)
        #expect(pixel.b > pixel.r + 60, "The blue pill covers the white arrow")
    }
}
