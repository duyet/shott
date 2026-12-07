import CoreGraphics
import Foundation
import Testing
@testable import Shott

struct StrokeModelTests {
    /// Recent edits are stored as JSON, so a stroke must come back exactly as it was saved.
    @Test func aStrokeSurvivesTheRoundTripThroughJSON() throws {
        let stroke = Stroke(
            kind: .marker, points: [PixelPoint(x: 1.5, y: 2), PixelPoint(x: 40, y: 80.25)], width: 0.7,
            tint: .custom(rgb: 0xF5CD2C))
        let state = ImageState(
            id: UUID(), crop: PixelRect(x: 0, y: 0, width: 100, height: 100), redactions: [], strokes: [stroke])
        let decoded = try JSONDecoder().decode(ImageState.self, from: JSONEncoder().encode(state))
        #expect(decoded == state)
        #expect(decoded.strokes.first?.id == stroke.id)
    }

    /// An edit kept in Recent before drawing existed has no `strokes` key. It must still open, with none, and keep
    /// everything else it had.
    @Test func anEditSavedBeforeDrawingOpensWithNone() throws {
        let old = #"{"crop":{"x":0,"y":0,"width":4,"height":2},"redactions":[],"quarters":1,"arrows":[],"texts":[]}"#
        let state = try JSONDecoder().decode(DocumentState.self, from: Data(old.utf8)).images[0]
        #expect(state.strokes.isEmpty)
        #expect(state.quarters == 1)
    }

    /// Recent keeps a document through its state, so a stroke left out there would be lost on reopen.
    @Test func aDocumentCarriesItsStrokesThroughItsState() {
        var document = RenderFixture.document()
        document.activeImage.strokes = [Stroke(points: [PixelPoint(x: 1, y: 2), PixelPoint(x: 30, y: 40)])]
        let reopened = ShotImage(source: document.activeImage.source, state: document.activeImage.state)
        #expect(reopened.strokes == document.activeImage.strokes)
    }

    @Test func aStrokeWidthStaysInRange() {
        #expect(Stroke(points: [], width: 7).width == 1)
        #expect(Stroke(points: [], width: -1).width == 0)
    }

    /// A quarter turn moves every point with the picture: `(x, y)` in a 100 by 200 frame lands on `(200 - y, x)`.
    @Test func aStrokeTurnsWithThePicture() {
        let stroke = Stroke(points: [PixelPoint(x: 10, y: 20), PixelPoint(x: 60, y: 150)])
        let turned = Orientation.rotateCW(stroke, in: PixelSize(width: 100, height: 200))
        #expect(turned.points == [PixelPoint(x: 180, y: 10), PixelPoint(x: 50, y: 60)])
        #expect(turned.width == stroke.width && turned.kind == stroke.kind)
    }

    /// A Recent decoded smaller than it was saved scales its strokes with the picture. The width is a share of the
    /// picture, so it stays.
    @Test func aStrokeScalesWithASmallerDecode() {
        let stroke = Stroke(points: [PixelPoint(x: 20, y: 40), PixelPoint(x: 100, y: 80)], width: 0.6)
        let state = ImageState(
            id: UUID(), crop: PixelRect(x: 0, y: 0, width: 200, height: 200), redactions: [], strokes: [stroke])
        let scaled = RecentStore.scaled(
            state, from: PixelSize(width: 200, height: 200), to: PixelSize(width: 100, height: 100))
        #expect(scaled.strokes[0].points == [PixelPoint(x: 10, y: 20), PixelPoint(x: 50, y: 40)])
        #expect(scaled.strokes[0].width == 0.6)
    }
}

struct StrokeGeometryTests {
    /// A finger moving along a ruler gives hundreds of points. The saved stroke keeps only its two ends.
    @Test func aStraightLineKeepsOnlyItsEnds() {
        let points = (0...500).map {
            PixelPoint(x: Double($0), y: 2 * Double($0) + ($0.isMultiple(of: 2) ? 0.2 : -0.2))
        }
        let simple = StrokeGeometry.simplified(points)
        #expect(simple.count == 2)
        #expect(simple.first == points.first && simple.last == points.last)
    }

    /// A circle keeps its shape: far fewer points, and none of the dropped ones further than the tolerance from what
    /// is kept.
    @Test func aCurveKeepsItsShapeWithFewerPoints() {
        let points = (0..<1000).map { index -> PixelPoint in
            let angle = Double(index) / 1000 * 2 * .pi
            return PixelPoint(x: 200 + 150 * cos(angle), y: 200 + 150 * sin(angle))
        }
        let simple = StrokeGeometry.simplified(points)
        #expect(simple.count < 100, "\(simple.count) points")
        #expect(simple.count > 8, "A circle needs more than a few corners")
        let kept = simple.map(\.cgPoint)
        for point in points {
            #expect(StrokeGeometry.distance(from: point.cgPoint, to: kept) <= StrokeGeometry.tolerance + 1e-9)
        }
    }

    /// The curve passes through every point, so the line drawn is the line the finger made.
    @Test func theSmoothedPathPassesThroughItsPoints() {
        let points = [CGPoint(x: 0, y: 0), CGPoint(x: 50, y: 40), CGPoint(x: 100, y: 0), CGPoint(x: 150, y: 60)]
        let path = StrokeGeometry.path(points)
        for point in points {
            #expect(path.copy(strokingWithWidth: 1, lineCap: .round, lineJoin: .round, miterLimit: 1).contains(point))
        }
    }

    @Test func theWidthMapsToAShareOfTheShortSideForEachKind() {
        #expect(abs(StrokeGeometry.lineWidth(.pen, width: 0, shortSide: 1000) - 3) < 1e-9)
        #expect(abs(StrokeGeometry.lineWidth(.pen, width: 1, shortSide: 1000) - 30) < 1e-9)
        #expect(abs(StrokeGeometry.lineWidth(.marker, width: 1, shortSide: 1000) - 80) < 1e-9)
        #expect(
            StrokeGeometry.lineWidth(.marker, width: 0, shortSide: 1000)
                > StrokeGeometry.lineWidth(.pen, width: 0, shortSide: 1000))
    }

    @Test func aTouchNearTheLineHitsAndOneFarAwayMisses() {
        let stroke = Stroke(points: [PixelPoint(x: 0, y: 100), PixelPoint(x: 200, y: 100)], width: 0)
        #expect(StrokeGeometry.touches(stroke, at: PixelPoint(x: 100, y: 108), reach: 10, shortSide: 1000))
        #expect(!StrokeGeometry.touches(stroke, at: PixelPoint(x: 100, y: 130), reach: 10, shortSide: 1000))
        #expect(!StrokeGeometry.touches(stroke, at: PixelPoint(x: 260, y: 100), reach: 10, shortSide: 1000))
    }
}

struct StrokeRenderTests {
    private let blue = (r: 0x3B, g: 0x82, b: 0xF6)

    private func isBlue(_ pixel: (r: Int, g: Int, b: Int, a: Int)) -> Bool {
        abs(pixel.r - blue.r) <= 2 && abs(pixel.g - blue.g) <= 2 && abs(pixel.b - blue.b) <= 2
    }

    private func isOrange(_ pixel: (r: Int, g: Int, b: Int, a: Int)) -> Bool {
        let orange = RenderFixture.orange
        return abs(pixel.r - Int(orange.r)) <= 2 && abs(pixel.g - Int(orange.g)) <= 2
            && abs(pixel.b - Int(orange.b)) <= 2
    }

    /// A 200 by 200 shot with one thick blue pen stroke that bends through three points.
    private func makeDocument() -> (ShotDocument, Stroke) {
        var document = RenderFixture.document(width: 200, height: 200)
        let stroke = Stroke(
            kind: .pen, points: [PixelPoint(x: 30, y: 60), PixelPoint(x: 100, y: 90), PixelPoint(x: 160, y: 50)],
            width: 1, tint: .blue)
        document.activeImage.strokes = [stroke]
        return (document, stroke)
    }

    /// The pen paints its tint on its line and nothing outside the stroke's bounds, which the bar and the hit test
    /// use.
    @Test func aPenPaintsItsTintInsideItsBoundsOnly() throws {
        let (document, stroke) = makeDocument()
        let grid = PixelGrid(try Renderer.render(document))
        #expect(isBlue(grid.pixel(100, 90)), "The middle point is on the line")
        let bounds = StrokeGeometry.bounds(of: stroke, shortSide: 200).insetBy(dx: -1, dy: -1)
        var painted = 0
        for y in 0..<200 {
            for x in 0..<200 where !isOrange(grid.pixel(x, y)) {
                painted += 1
                #expect(bounds.contains(CGPoint(x: x, y: y)), "(\(x), \(y)) is painted outside the bounds")
            }
        }
        #expect(painted > 300, "The stroke paints a line, not a dot")
    }

    /// The preview is the same render at a smaller size, so the stroke lands on the same part of the picture.
    @Test func theExportMatchesThePreview() throws {
        let (document, _) = makeDocument()
        let preview = PixelGrid(try Renderer.render(document, maxPixel: 100))
        #expect(isBlue(preview.pixel(50, 45)))
        #expect(isOrange(preview.pixel(50, 90)))
    }

    /// A stroke is cut by the crop like the picture under it, and shifted with it.
    @Test func aStrokeIsShiftedAndClippedByTheCrop() throws {
        var (document, _) = makeDocument()
        document.activeImage.crop = PixelRect(x: 100, y: 0, width: 100, height: 200)
        let grid = PixelGrid(try Renderer.render(document))
        #expect(grid.width == 100)
        #expect(isBlue(grid.pixel(0, 90)), "The middle point sits on the cut edge")
        #expect(isBlue(grid.pixel(60, 50)), "The end at x 160 is at 60 in the crop")
    }

    /// A turned picture keeps the stroke where it was drawn on it.
    @Test func aStrokeFollowsATurn() throws {
        var (document, stroke) = makeDocument()
        let size = document.activeImage.orientedSize
        document.activeImage.quarters = 1
        document.activeImage.crop = PixelRect(document.activeImage.orientedSize)
        document.activeImage.strokes = [Orientation.rotateCW(stroke, in: size)]
        let grid = PixelGrid(try Renderer.render(document))
        // (100, 90) in a 200 by 200 frame turns to (200 - 90, 100).
        #expect(isBlue(grid.pixel(110, 100)))
    }

    /// A tap leaves a dot, with either kind.
    @Test(arguments: StrokeKind.allCases)
    func aSinglePointLeavesADot(kind: StrokeKind) throws {
        var document = RenderFixture.document(width: 200, height: 200)
        document.activeImage.strokes = [Stroke(kind: kind, points: [PixelPoint(x: 100, y: 100)], width: 1, tint: .ink)]
        let grid = PixelGrid(try Renderer.render(document))
        #expect(!isOrange(grid.pixel(100, 100)), "\(kind) leaves a mark at the tap")
        #expect(isOrange(grid.pixel(100, 150)))
    }

    /// A marker over dark words leaves them dark, so they stay readable, and only tints the light ground. A pen of
    /// the same color covers the words.
    @Test func aMarkerLeavesTheWordsUnderItReadable() throws {
        // Left half ink, right half white: a word and the paper around it.
        let image = Fixtures.image(width: 200, height: 100) { x, _ in x < 100 ? (20, 20, 20) : (255, 255, 255) }
        let yellow = RedactTint.custom(rgb: 0xF5CD2C)
        func render(_ kind: StrokeKind) throws -> PixelGrid {
            var document = ShotDocument(source: SourceImage(image))
            document.activeImage.strokes = [
                Stroke(
                    kind: kind, points: [PixelPoint(x: 10, y: 50), PixelPoint(x: 190, y: 50)], width: 1, tint: yellow)
            ]
            return PixelGrid(try Renderer.render(document))
        }
        let marked = try render(.marker)
        let word = marked.pixel(50, 50)
        #expect(word.r < 40 && word.g < 40 && word.b < 40, "The ink stays dark under a marker: \(word)")
        let paper = marked.pixel(150, 50)
        #expect(paper.b < 200, "The paper takes the yellow: \(paper)")
        #expect(paper.r > 240 && paper.b > 130, "The marker is see-through, not the full yellow: \(paper)")

        let inked = try render(.pen).pixel(50, 50)
        #expect(abs(inked.r - 0xF5) <= 2 && abs(inked.b - 0x2C) <= 2, "A pen covers the words: \(inked)")
    }

    /// Markers are drawn under pens, whatever order they were added in, so a highlight never dims ink over it.
    @Test func aPenStaysOverAMarker() throws {
        var document = RenderFixture.document(width: 200, height: 200)
        document.activeImage.strokes = [
            Stroke(kind: .pen, points: [PixelPoint(x: 100, y: 20), PixelPoint(x: 100, y: 180)], width: 1, tint: .blue),
            Stroke(
                kind: .marker, points: [PixelPoint(x: 20, y: 100), PixelPoint(x: 180, y: 100)], width: 1, tint: .ink),
        ]
        let grid = PixelGrid(try Renderer.render(document))
        #expect(isBlue(grid.pixel(100, 100)))
    }
}
