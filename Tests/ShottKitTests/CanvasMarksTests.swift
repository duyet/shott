import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// Lines, arrows and notes can sit on the backdrop. They stay on their screenshot, in its turned frame, so they move
/// with it, but the crop no longer cuts them (docs/design/canvas-marks.md).
struct CanvasMarksTests {
    /// A flat green backdrop with no shadow and square corners, so every pixel around the card is plain green.
    static let green = Backdrop(padding: 1, shadow: 0, innerRadius: 0, fill: .solid(RGBA(0, 1, 0, 1)))

    private func document(backdrop: Backdrop? = green) -> ShotDocument {
        RenderFixture.document(width: 100, height: 100, backdrop: backdrop)
    }

    private func imageRect(_ doc: ShotDocument) -> CGRect {
        Layout.composition(for: doc).placements[0].imageRect
    }

    private func isBlue(_ pixel: (r: Int, g: Int, b: Int, a: Int)) -> Bool {
        pixel.b > 200 && pixel.r < 120 && pixel.g < 170
    }

    private func isGreen(_ pixel: (r: Int, g: Int, b: Int, a: Int)) -> Bool {
        pixel.g == 255 && pixel.r == 0 && pixel.b == 0
    }

    /// A short level pen line, 3 pixels thick on a 100 pixel shot, whose middle row is `y`.
    private func line(x: ClosedRange<Double>, y: Double) -> Stroke {
        Stroke(
            kind: .pen, points: [PixelPoint(x: x.lowerBound, y: y), PixelPoint(x: x.upperBound, y: y)], width: 1,
            tint: .blue)
    }

    /// A line left of the screenshot is drawn on the backdrop, where the old renderer cut it away.
    @Test func aLineLeftOfTheScreenshotIsDrawnOnTheBackdrop() throws {
        var doc = document()
        doc.activeImage.strokes = [line(x: -20...(-5), y: 50)]
        let rect = imageRect(doc)
        #expect(rect.minX >= 25, "The padding leaves room left of the screenshot")
        let grid = PixelGrid(try Renderer.render(doc))
        #expect(isBlue(grid.pixel(Int(rect.minX) - 12, Int(rect.minY) + 50)), "The line is on the backdrop")
        #expect(isGreen(grid.pixel(Int(rect.minX) - 12, Int(rect.minY) + 20)), "Only the line, not the backdrop")
    }

    /// An arrow above the screenshot and a note below it are drawn on the backdrop too.
    @Test func anArrowAndANoteAreDrawnOnTheBackdrop() throws {
        var doc = document()
        doc.activeImage.arrows = [
            Arrow(start: PixelPoint(x: 10, y: -15), end: PixelPoint(x: 90, y: -15), style: .line, width: 1, tint: .blue)
        ]
        let note = TextNote(string: "Hi", center: PixelPoint(x: 50, y: 115), size: 1, style: .label, tint: .blue)
        doc.activeImage.texts = [note]
        let rect = imageRect(doc)
        let grid = PixelGrid(try Renderer.render(doc))
        #expect(isBlue(grid.pixel(Int(rect.minX) + 40, Int(rect.minY) - 15)), "The arrow runs above the screenshot")
        let box = TextNoteLayout(note, shortSide: 100).box
        let pill = grid.pixel(Int(rect.minX + 50 + box.minX) + 3, Int(rect.minY) + 115)
        #expect(abs(pill.r - 0x3B) <= 3 && abs(pill.g - 0x82) <= 3 && abs(pill.b - 0xF6) <= 3, "The pill is below it")
    }

    /// With no backdrop the canvas is the shot, so a line past its edge is cut by the canvas edge.
    @Test func withNoBackdropTheCanvasEdgeCutsAMark() throws {
        var doc = document(backdrop: nil)
        doc.activeImage.strokes = [line(x: -20...(-5), y: 50)]
        let grid = PixelGrid(try Renderer.render(doc))
        #expect(grid.width == 100 && grid.height == 100)
        for y in 45...55 {
            #expect(!isBlue(grid.pixel(0, y)), "Nothing of the line shows at (0, \(y))")
        }
    }

    /// A mark on the backdrop belongs to its screenshot: more padding moves the screenshot, and the line moves with it,
    /// keeping its place beside the picture.
    @Test func aLineOnTheBackdropMovesWithThePadding() throws {
        for padding in [0.5, 1.0] {
            var doc = document()
            doc.backdrop?.padding = padding
            doc.activeImage.strokes = [line(x: -14...(-6), y: 50)]
            let rect = imageRect(doc)
            let grid = PixelGrid(try Renderer.render(doc))
            #expect(isBlue(grid.pixel(Int(rect.minX) - 10, Int(rect.minY) + 50)), "padding \(padding)")
            #expect(isGreen(grid.pixel(Int(rect.minX) - 10, Int(rect.minY) + 30)), "padding \(padding)")
        }
        var near = document()
        near.backdrop?.padding = 0.5
        var far = document()
        #expect(imageRect(far).minX - imageRect(near).minX >= 10, "The screenshot itself moved")
        far.activeImage.strokes = [line(x: -14...(-6), y: 50)]
        let grid = PixelGrid(try Renderer.render(far))
        let old = imageRect(near)
        #expect(isGreen(grid.pixel(Int(old.minX) - 10, Int(old.minY) + 50)), "The line left where the padding was")
    }

    /// Marks are drawn over every screenshot: a line of the first screenshot that runs over the second shows on it.
    @Test func aMarkIsDrawnOverTheOtherScreenshots() throws {
        let first = ShotImage(source: SourceImage(RenderFixture.image(width: 100, height: 100)))
        let second = ShotImage(source: SourceImage(RenderFixture.image(width: 100, height: 100)))
        var doc = ShotDocument(images: [first, second], backdrop: Self.green)
        let composition = Layout.composition(for: doc)
        let over = CGPoint(x: composition.placements[1].imageRect.midX, y: composition.placements[1].imageRect.midY)
        let local = composition.placements[0].imagePoint(of: over)
        #expect(local.x > 100, "The point is past the first screenshot, on the second")
        let stroke = line(x: (Double(local.x) - 8)...(Double(local.x) + 8), y: Double(local.y))
        doc.updateImage(first.id) { $0.strokes = [stroke] }
        let grid = PixelGrid(try Renderer.render(doc))
        #expect(isBlue(grid.pixel(Int(over.x), Int(over.y))), "The first screenshot's line is on top of the second")
    }

    /// An edit saved before marks could sit on the backdrop opens. A line it drew past the picture's edge, which the
    /// old renderer cut away, now shows on the backdrop beside its screenshot.
    @Test func anOldEditWithALinePastTheEdgeOpensAndShowsIt() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-canvas-marks-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let id = UUID(uuidString: "7A1C2B8E-0F5A-4B8E-9C1D-2A3B4C5D6E7F")!
        let folder = directory.appending(path: id.uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let png = try Exporter.pngData(RenderFixture.image(width: 100, height: 100))
        try png.write(to: folder.appending(path: "source.png"))
        let json = """
            {"edit":{"id":"7A1C2B8E-0F5A-4B8E-9C1D-2A3B4C5D6E7F","createdAt":0,"updatedAt":1,\
            "pixelSize":{"width":100,"height":100}},\
            "state":{"crop":{"x":0,"y":0,"width":100,"height":100},\
            "backdrop":{"padding":1,"shadow":0,"inset":0,"outerRadius":0,"innerRadius":0,"aspect":"auto",\
            "offsetX":0,"offsetY":0,\
            "fill":{"solid":{"_0":{"r":0,"g":1,"b":0,"a":1}}}},\
            "redactions":[],\
            "strokes":[{"id":"3B0C0D0E-1111-2222-3333-444455556666","kind":"pen",\
            "points":[{"x":-20,"y":50},{"x":-5,"y":50}],"width":1,"tint":"blue"}]},\
            "sourceSize":{"width":100,"height":100}}
            """
        try Data(json.utf8).write(to: folder.appending(path: "document.json"))
        let doc = try await RecentStore(directory: directory).load(id)
        let stroke = try #require(doc.activeImage.strokes.first)
        #expect(stroke.points == [PixelPoint(x: -20, y: 50), PixelPoint(x: -5, y: 50)], "Points outside load as saved")
        #expect(doc.activeImage.arrows.isEmpty && doc.activeImage.texts.isEmpty)
        let rect = imageRect(doc)
        let grid = PixelGrid(try Renderer.render(doc))
        #expect(isBlue(grid.pixel(Int(rect.minX) - 12, Int(rect.minY) + 50)))
    }

    /// A point outside the picture is saved as it is, negative or past the size.
    @Test func pointsOutsideThePictureRoundTrip() throws {
        let state = ImageState(
            id: UUID(), crop: PixelRect(x: 0, y: 0, width: 100, height: 100), redactions: [],
            arrows: [Arrow(start: PixelPoint(x: -30.5, y: 140), end: PixelPoint(x: 160, y: -12))],
            texts: [TextNote(string: "Hi", center: PixelPoint(x: -40, y: 220))],
            strokes: [line(x: -20...(-5), y: 150)])
        let decoded = try JSONDecoder().decode(ImageState.self, from: try JSONEncoder().encode(state))
        #expect(decoded == state)
    }
}

/// The editor draws, places and keeps marks on the whole canvas, and reports where each new one starts.
@MainActor
struct CanvasMarksEditingTests {
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "CanvasMarksEditingTests.\(UUID().uuidString)"))
    }

    /// A 200 by 400 shot. With the green backdrop the padding is 60 pixels on every side.
    private func makeModel(backdrop: Backdrop? = CanvasMarksTests.green) throws -> (EditorModel, Analytics) {
        let analyticsDefaults = try makeDefaults()
        analyticsDefaults.set(true, forKey: Analytics.optOutKey)
        analyticsDefaults.set(Analytics.consentVersion, forKey: SettingKey.analyticsConsentVersion)
        let analytics = Analytics(defaults: analyticsDefaults, isActive: true)
        let root = FileManager.default.temporaryDirectory.appending(
            path: "shott-canvas-marks-\(UUID().uuidString)", directoryHint: .isDirectory)
        let recents = RecentStore(
            directory: root.appending(path: "Recents"),
            photos: PhotoBackdropStore(directory: root.appending(path: "Backdrops")))
        let document = ShotDocument(
            source: SourceImage(RenderFixture.image(width: 200, height: 400)), backdrop: backdrop)
        let model = EditorModel(
            document: document, recentID: UUID(), defaults: try makeDefaults(), recents: recents, analytics: analytics)
        return (model, analytics)
    }

    private func marks(_ analytics: Analytics) -> [[String: String]] {
        analytics.queue.filter { $0.name == .markAdded }.map(\.properties)
    }

    /// The canvas runs past the picture by the padding, and a point is held on it, not on the picture.
    @Test func marksAreHeldOnTheCanvasNotThePicture() throws {
        let (model, _) = try makeModel()
        #expect(model.canvasBounds == CGRect(x: -60, y: -60, width: 320, height: 520))
        #expect(model.onCanvas(CGPoint(x: -30, y: 450)) == CGPoint(x: -30, y: 450), "The backdrop is in reach")
        #expect(model.onCanvas(CGPoint(x: -100, y: 500)) == CGPoint(x: -60, y: 460), "Past the canvas it stops")

        let (bare, _) = try makeModel(backdrop: nil)
        #expect(bare.canvasBounds == CGRect(x: 0, y: 0, width: 200, height: 400), "With no backdrop it is the picture")
    }

    /// A note may grow until it fills the canvas, which a backdrop makes bigger than the picture.
    @Test func aNoteCanGrowToTheCanvas() throws {
        let (model, _) = try makeModel()
        let (bare, _) = try makeModel(backdrop: nil)
        let note = TextNote(string: "Hello", center: PixelPoint(x: 100, y: 200))
        let onCanvas = model.clampedTextSize(TextNoteLayout.maxSize, for: note)
        let onPicture = bare.clampedTextSize(TextNoteLayout.maxSize, for: note)
        #expect(onCanvas > onPicture)
        var big = note
        big.size = onCanvas
        let bounds = TextNoteLayout(big, shortSide: 200).bounds
        #expect(bounds.width <= 321 && bounds.width > 300, "As wide as the canvas: \(bounds)")
    }

    /// Each new line, arrow and note is reported once, with its kind and whether it starts on the backdrop. Moving or
    /// bending one is not a new mark.
    @Test func eachNewMarkReportsItsKindAndPlace() throws {
        let (model, analytics) = try makeModel()
        model.open(.draw)
        model.addStroke([PixelPoint(x: -30, y: 100), PixelPoint(x: 50, y: 100)])
        model.chooseDrawMode(.marker)
        model.addStroke([PixelPoint(x: 20, y: 100), PixelPoint(x: 150, y: 100)])

        let arrow = model.beginArrow(at: PixelPoint(x: 100, y: -40))
        var drawn = arrow
        drawn.end = PixelPoint(x: 100, y: 100)
        drawn.control = PixelPoint(x: 100, y: 30)
        model.setArrow(drawn)
        model.finishArrowGesture()
        let moved = try #require(model.beginArrowReshape(arrow.id))
        model.setArrow(moved.moved(by: CGSize(width: 10, height: 10)))
        model.finishArrowGesture()

        model.addText(at: PixelPoint(x: 100, y: 430))
        #expect(
            marks(analytics) == [
                ["kind": "pen", "place": "backdrop"], ["kind": "marker", "place": "image"],
                ["kind": "arrow", "place": "backdrop"], ["kind": "note", "place": "backdrop"],
            ])
    }

    /// The note the Text tool opens with is Shott's own, so it is not reported as one the user added.
    @Test func theNoteTextOpensWithIsNotReported() throws {
        let (model, analytics) = try makeModel()
        model.open(.text)
        #expect(model.document.activeImage.texts.count == 1)
        #expect(marks(analytics).isEmpty)
    }

    /// An arrow too short to keep is dropped, and so is its report.
    @Test func aDroppedArrowIsNotReported() throws {
        let (model, analytics) = try makeModel()
        model.open(.draw)
        model.chooseDrawMode(.arrow)
        model.beginArrow(at: PixelPoint(x: 100, y: 100))
        model.finishArrowGesture()
        #expect(model.document.activeImage.arrows.isEmpty)
        #expect(marks(analytics).isEmpty)
    }
}
