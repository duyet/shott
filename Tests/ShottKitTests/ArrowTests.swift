import CoreGraphics
import Foundation
import Testing
@testable import Shott

struct ArrowModelTests {
    /// Recent edits are stored as JSON, so an arrow must come back exactly as it was saved.
    @Test func anArrowSurvivesTheRoundTripThroughJSON() throws {
        let arrow = Arrow(
            start: PixelPoint(x: 10.5, y: 20), control: PixelPoint(x: 40, y: 80.25), end: PixelPoint(x: 90, y: 30),
            style: .double, width: 0.8, tint: .custom(rgb: 0x2C80F5))
        let state = ImageState(
            id: UUID(), crop: PixelRect(x: 0, y: 0, width: 100, height: 100), redactions: [], arrows: [arrow])
        let decoded = try JSONDecoder().decode(ImageState.self, from: JSONEncoder().encode(state))
        #expect(decoded == state)
        #expect(decoded.arrows.first?.id == arrow.id)
    }

    /// An edit kept in Recent before arrows existed has no `arrows` key. It must still open, with none.
    @Test func anEditSavedBeforeArrowsOpensWithNone() throws {
        let old = #"{"crop":{"x":0,"y":0,"width":4,"height":2},"redactions":[],"quarters":1}"#
        let state = try JSONDecoder().decode(DocumentState.self, from: Data(old.utf8)).images[0]
        #expect(state.arrows.isEmpty)
        #expect(state.quarters == 1)
        #expect(state.crop == PixelRect(x: 0, y: 0, width: 4, height: 2))
    }

    /// #37: an arrow saved before it could have its own edge color has no `edge` key. It opens with the automatic edge,
    /// and an arrow with no edge is saved without the key, so older Recents and new ones stay the same.
    @Test func anArrowSavedBeforeEdgesOpensWithTheAutomaticEdge() throws {
        let old = #"""
            {"id":"5A1D3E2C-7B8F-4C1A-9E6D-2F4B8A7C1D3E","start":{"x":1,"y":2},"control":{"x":3,"y":4},
            "end":{"x":5,"y":6},"style":"line","width":0.5,"tint":"blue"}
            """#
        let arrow = try JSONDecoder().decode(Arrow.self, from: Data(old.utf8))
        #expect(arrow.edge == nil)
        #expect(arrow.tint == .blue && arrow.style == .line)
        let saved = String(decoding: try JSONEncoder().encode(arrow), as: UTF8.self)
        #expect(!saved.contains("edge"))

        var edged = arrow
        edged.edge = .custom(rgb: 0x2CF55E)
        #expect(try JSONDecoder().decode(Arrow.self, from: JSONEncoder().encode(edged)).edge == .custom(rgb: 0x2CF55E))
    }

    @Test func aDocumentCarriesItsArrowsThroughItsState() {
        var document = RenderFixture.document()
        document.activeImage.arrows = [Arrow(start: PixelPoint(x: 1, y: 2), end: PixelPoint(x: 30, y: 40))]
        let reopened = ShotImage(source: document.activeImage.source, state: document.activeImage.state)
        #expect(reopened.arrows == document.activeImage.arrows)
    }

    @Test func aNewArrowIsStraightAndItsWidthStaysInRange() {
        let arrow = Arrow(start: PixelPoint(x: 0, y: 0), end: PixelPoint(x: 100, y: 40), width: 7)
        #expect(arrow.control == PixelPoint(x: 50, y: 20))
        #expect(arrow.width == 1)
    }

    /// A quarter turn moves every point with the picture: `(x, y)` in a 100 by 200 frame lands on `(200 - y, x)`.
    @Test func anArrowTurnsWithThePicture() {
        let arrow = Arrow(
            start: PixelPoint(x: 10, y: 20), control: PixelPoint(x: 30, y: 90), end: PixelPoint(x: 60, y: 150))
        let turned = Orientation.rotateCW(arrow, in: PixelSize(width: 100, height: 200))
        #expect(turned.start == PixelPoint(x: 180, y: 10))
        #expect(turned.control == PixelPoint(x: 110, y: 30))
        #expect(turned.end == PixelPoint(x: 50, y: 60))
    }

    /// A Recent decoded smaller than it was saved scales its arrows with the picture.
    @Test func anArrowScalesWithASmallerDecode() {
        let arrow = Arrow(start: PixelPoint(x: 20, y: 40), end: PixelPoint(x: 100, y: 80))
        let state = ImageState(
            id: UUID(), crop: PixelRect(x: 0, y: 0, width: 200, height: 200), redactions: [], arrows: [arrow])
        let scaled = RecentStore.scaled(
            state, from: PixelSize(width: 200, height: 200), to: PixelSize(width: 100, height: 100))
        #expect(scaled.arrows[0].start == PixelPoint(x: 10, y: 20))
        #expect(scaled.arrows[0].control == PixelPoint(x: 30, y: 30))
        #expect(scaled.arrows[0].end == PixelPoint(x: 50, y: 40))
        #expect(scaled.arrows[0].width == arrow.width, "The width is a share of the picture, so it needs no scaling")
    }
}

struct ArrowGeometryTests {
    private func near(_ a: CGPoint, _ b: CGPoint, within tolerance: CGFloat = 0.001) -> Bool {
        abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance
    }

    /// The middle handle sits on the arrow: the curve must pass through it, not merely bend toward it.
    @Test func theCurvePassesThroughItsMiddleHandle() {
        let curve = ArrowGeometry.Curve(
            start: CGPoint(x: 0, y: 0), through: CGPoint(x: 40, y: 70), end: CGPoint(x: 100, y: 10))
        #expect(near(curve.point(at: 0), curve.start))
        #expect(near(curve.point(at: 0.5), curve.through))
        #expect(near(curve.point(at: 1), curve.end))
        let samples = curve.samples(10)
        #expect(samples.count == 11)
        #expect(near(samples[5], curve.through))
    }

    @Test func aStraightArrowIsAsLongAsTheGapBetweenItsEnds() {
        let arrow = Arrow(start: PixelPoint(x: 0, y: 0), end: PixelPoint(x: 30, y: 40))
        #expect(abs(arrow.length - 50) < 0.001)
        let bent = Arrow(
            start: PixelPoint(x: 0, y: 0), control: PixelPoint(x: 15, y: 60), end: PixelPoint(x: 30, y: 40))
        #expect(bent.length > 50, "A bend makes the path longer")
    }

    @Test func theHeadPointsAlongTheLineWithItsTipOnTheEnd() {
        let line = [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0)]
        let head = ArrowGeometry.head(endOf: line, length: 30, halfWidth: 10)
        #expect(near(head.tip, CGPoint(x: 100, y: 0)))
        #expect(near(head.base, CGPoint(x: 70, y: 0)))
        #expect(near(head.left, CGPoint(x: 70, y: 10)))
        #expect(near(head.right, CGPoint(x: 70, y: -10)))
    }

    /// On a bend the head turns with the curve: it points along the last stretch, not along start to end.
    @Test func theHeadFollowsABend() {
        let curve = ArrowGeometry.Curve(
            start: CGPoint(x: 0, y: 0), through: CGPoint(x: 50, y: 60), end: CGPoint(x: 100, y: 0))
        let head = ArrowGeometry.head(endOf: curve.samples(), length: 20, halfWidth: 8)
        #expect(near(head.tip, curve.end))
        #expect(head.base.y > 5, "The curve comes down into the end, so the back of the head sits below the tip")
        let left = ArrowGeometry.distance(head.left, head.tip)
        let right = ArrowGeometry.distance(head.right, head.tip)
        #expect(abs(left - right) < 0.001, "The two corners are the same distance from the tip")
    }

    /// The head grows with the line: twice the width gives a V twice as wide.
    @Test func theHeadIsProportionalToTheWidth() throws {
        let curve = ArrowGeometry.Curve(
            start: CGPoint(x: 0, y: 0), through: CGPoint(x: 200, y: 0), end: CGPoint(x: 400, y: 0))
        let thin = try #require(ArrowGeometry.shape(.line, curve: curve, lineWidth: 10))
        let thick = try #require(ArrowGeometry.shape(.line, curve: curve, lineWidth: 20))
        let span = 2 * ArrowGeometry.wingHalfWidth
        #expect(abs(thin.path.boundingBoxOfPath.height - span * 10) < 0.01)
        #expect(abs(thick.path.boundingBoxOfPath.height - span * 20) < 0.01)
        #expect(abs(thin.strokeWidth - 10) < 0.001 && abs(thick.strokeWidth - 20) < 0.001)
    }

    @Test func theBoldShapeIsThinAtTheTailAndWideAtTheHead() throws {
        let curve = ArrowGeometry.Curve(
            start: CGPoint(x: 0, y: 0), through: CGPoint(x: 200, y: 0), end: CGPoint(x: 400, y: 0))
        let bold = try #require(ArrowGeometry.shape(.bold, curve: curve, lineWidth: 10))
        #expect(bold.isClosed)
        #expect(!bold.path.contains(CGPoint(x: 2, y: 4)), "The tail is thinner than the line width")
        #expect(bold.path.contains(CGPoint(x: 360, y: 4)), "The neck is wider than the tail")
        #expect(bold.path.contains(CGPoint(x: 370, y: 14)), "The head is wider than the neck")
        #expect(!bold.path.contains(CGPoint(x: 360, y: 14)))
    }

    @Test func aTwoHeadedArrowHasAHeadAtItsStartToo() throws {
        let curve = ArrowGeometry.Curve(
            start: CGPoint(x: 100, y: 0), through: CGPoint(x: 300, y: 0), end: CGPoint(x: 500, y: 0))
        let one = try #require(ArrowGeometry.shape(.line, curve: curve, lineWidth: 10))
        let two = try #require(ArrowGeometry.shape(.double, curve: curve, lineWidth: 10))
        // Halfway along one side of the V at the start.
        let onTheStartHead = CGPoint(
            x: 100 + 10 * ArrowGeometry.wingLength / 2, y: 10 * ArrowGeometry.wingHalfWidth / 2)
        func stroked(_ shape: ArrowGeometry.Shape) -> CGPath {
            shape.path.copy(strokingWithWidth: 2, lineCap: .round, lineJoin: .round, miterLimit: 10)
        }
        #expect(!stroked(one).contains(onTheStartHead))
        #expect(stroked(two).contains(onTheStartHead))
    }

    @Test func aShortArrowGetsThinnerAndAnArrowWithNoLengthDrawsNothing() throws {
        let short = ArrowGeometry.Curve(
            start: CGPoint(x: 0, y: 0), through: CGPoint(x: 10, y: 0), end: CGPoint(x: 20, y: 0))
        let shape = try #require(ArrowGeometry.shape(.bold, curve: short, lineWidth: 30))
        #expect(abs(shape.width - 4) < 0.001, "A fifth of its length")
        let point = ArrowGeometry.Curve(start: .zero, through: .zero, end: .zero)
        #expect(ArrowGeometry.shape(.line, curve: point, lineWidth: 10) == nil)
    }

    /// Dragging an end must not bend a straight arrow, and a bent one keeps its bend.
    @Test func movingAnEndCarriesTheMiddle() {
        let straight = Arrow(start: PixelPoint(x: 0, y: 0), end: PixelPoint(x: 100, y: 0))
        let moved = straight.moving(end: PixelPoint(x: 60, y: 80))
        #expect(near(moved.control.cgPoint, CGPoint(x: 30, y: 40)))
        #expect(moved.start == straight.start)

        let bent = Arrow(
            start: PixelPoint(x: 0, y: 0), control: PixelPoint(x: 50, y: 20), end: PixelPoint(x: 100, y: 0))
        let longer = bent.moving(end: PixelPoint(x: 200, y: 0))
        #expect(near(longer.control.cgPoint, CGPoint(x: 100, y: 40)), "Twice as long, so the bend is twice as deep")
        let turned = bent.moving(start: PixelPoint(x: 100, y: 100))
        #expect(near(turned.control.cgPoint, CGPoint(x: 120, y: 50)), "The bend stays on the same side")
    }

    @Test func theWidthMapsToAShareOfTheShortSide() {
        #expect(abs(ArrowGeometry.lineWidth(0, shortSide: 1000) - 8) < 0.001)
        #expect(abs(ArrowGeometry.lineWidth(1, shortSide: 1000) - 45) < 0.001)
        let small = ArrowGeometry.lineWidth(0.5, shortSide: 1000)
        #expect(abs(ArrowGeometry.lineWidth(0.5, shortSide: 2000) - 2 * small) < 0.001, "It scales with the picture")
        #expect(ArrowGeometry.lineWidth(0, shortSide: 20) == 1, "Never thinner than a pixel")
    }

    @Test func aPointIsMeasuredToTheCurve() {
        let arrow = Arrow(start: PixelPoint(x: 0, y: 0), end: PixelPoint(x: 100, y: 0))
        #expect(abs(arrow.distance(to: CGPoint(x: 50, y: 12)) - 12) < 0.001)
        #expect(abs(arrow.distance(to: CGPoint(x: 130, y: 40)) - 50) < 0.001)
    }
}

struct ArrowRenderTests {
    private let blue = (r: 0x3B, g: 0x82, b: 0xF6)

    private func isBlue(_ pixel: (r: Int, g: Int, b: Int, a: Int)) -> Bool {
        abs(pixel.r - blue.r) <= 2 && abs(pixel.g - blue.g) <= 2 && abs(pixel.b - blue.b) <= 2 && pixel.a == 255
    }

    private func isOrange(_ pixel: (r: Int, g: Int, b: Int, a: Int)) -> Bool {
        let orange = RenderFixture.orange
        return abs(pixel.r - Int(orange.r)) <= 2 && abs(pixel.g - Int(orange.g)) <= 2
            && abs(pixel.b - Int(orange.b)) <= 2
    }

    /// A 200 by 200 shot with one thick blue line arrow along y = 60, from x = 20 to x = 180. Its line is 9 pixels
    /// thick, so the row at y = 60 is inside it.
    private func makeDocument(backdrop: Backdrop? = nil) -> ShotDocument {
        var document = RenderFixture.document(width: 200, height: 200, backdrop: backdrop)
        document.activeImage.arrows = [
            Arrow(
                start: PixelPoint(x: 20, y: 60), end: PixelPoint(x: 180, y: 60), style: .line, width: 1, tint: .blue)
        ]
        return document
    }

    @Test func anArrowPixelIsTheTint() throws {
        let grid = PixelGrid(try Renderer.render(makeDocument()))
        #expect(grid.width == 200 && grid.height == 200)
        #expect(isBlue(grid.pixel(60, 60)), "The middle of the line is the tint")
        #expect(isBlue(grid.pixel(120, 61)))
        #expect(isOrange(grid.pixel(60, 140)), "The arrow sits at the top: y runs down, as in the editor")
        #expect(isOrange(grid.pixel(5, 60)), "Nothing is drawn before the start")
    }

    @Test(arguments: ArrowStyle.allCases)
    func everyStyleDrawsInTheTint(style: ArrowStyle) throws {
        var document = RenderFixture.document(width: 400, height: 400)
        document.activeImage.arrows = [
            Arrow(
                start: PixelPoint(x: 40, y: 100), end: PixelPoint(x: 360, y: 100), style: style, width: 1,
                tint: .blue)
        ]
        let grid = PixelGrid(try Renderer.render(document))
        // The outline style is tinted along its edges only, so each column is looked at across the arrow.
        let blues = (0..<400).filter { x in (88...112).contains { y in isBlue(grid.pixel(x, y)) } }
        #expect(blues.count > 150, "\(style) leaves a long run of the tint along the arrow")
        #expect(isOrange(grid.pixel(200, 300)))
    }

    /// The preview is the same render at a smaller size, so the arrow lands on the same part of the picture.
    @Test func theExportMatchesThePreview() throws {
        let export = PixelGrid(try Renderer.render(makeDocument()))
        let preview = PixelGrid(try Renderer.render(makeDocument(), maxPixel: 100))
        #expect(preview.width == 100 && preview.height == 100)
        for x in [20, 40, 60, 80] {
            #expect(isBlue(preview.pixel(x, 30)), "The preview has the line at x \(x)")
            #expect(isBlue(export.pixel(x * 2, 60)), "The export has the line at x \(x * 2)")
        }
        #expect(isOrange(preview.pixel(30, 70)) && isOrange(export.pixel(60, 140)))
    }

    /// Under a backdrop the arrow stays on the screenshot, wherever the layout puts it, in preview and export.
    @Test func anArrowFollowsTheScreenshotOntoABackdrop() throws {
        let backdrop = Backdrop(padding: 0.5, shadow: 0, innerRadius: 0, fill: .solid(RGBA(0, 1, 0, 1)))
        let document = makeDocument(backdrop: backdrop)
        let layout = RenderFixture.canvas(document)
        let export = PixelGrid(try Renderer.render(document))
        let x = Int(layout.imageRect.minX), y = Int(layout.imageRect.minY)
        #expect(x > 0 && y > 0)
        #expect(isBlue(export.pixel(x + 60, y + 60)))
        #expect(isOrange(export.pixel(x + 60, y + 140)))
        let green = export.pixel(x / 2, y + 60)
        #expect(green.g == 255 && green.r == 0, "The arrow is on the screenshot, not on the backdrop")

        let preview = PixelGrid(try Renderer.render(document, maxPixel: layout.size.width / 2))
        #expect(isBlue(preview.pixel((x + 60) / 2, (y + 60) / 2)))
    }

    /// An arrow is cut by the crop like the picture under it, and one that is wholly outside leaves no trace.
    @Test func anArrowIsClippedByTheCrop() throws {
        var cropped = makeDocument()
        cropped.activeImage.crop = PixelRect(x: 100, y: 0, width: 100, height: 200)
        let grid = PixelGrid(try Renderer.render(cropped))
        #expect(grid.width == 100 && grid.height == 200)
        #expect(isBlue(grid.pixel(10, 60)), "The part inside the crop is drawn, shifted by the crop")
        #expect(isBlue(grid.pixel(0, 60)), "The line runs up to the cut edge")
        #expect(isOrange(grid.pixel(95, 60)), "The arrow ends at x 180, which is 80 in the crop")

        var outside = makeDocument()
        outside.activeImage.crop = PixelRect(x: 0, y: 100, width: 200, height: 100)
        let bare = PixelGrid(try Renderer.render(outside))
        for (x, y) in [(60, 0), (100, 3), (180, 10), (20, 50)] {
            #expect(isOrange(bare.pixel(x, y)), "Nothing of an arrow above the crop shows at (\(x), \(y))")
        }
    }

    /// #37: testers asked for their own arrow edge color. A 1000 pixel shot with a thick blue line arrow along y = 500,
    /// sampled in the middle of the edge just above the shaft (the shadow falls below it).
    private func edgePixel(_ edge: RedactTint?) throws -> (r: Int, g: Int, b: Int, a: Int) {
        var document = RenderFixture.document(width: 1000, height: 1000)
        document.activeImage.arrows = [
            Arrow(
                start: PixelPoint(x: 100, y: 500), end: PixelPoint(x: 900, y: 500), style: .line, width: 1,
                tint: .blue, edge: edge)
        ]
        let lineWidth = CGFloat(ArrowGeometry.lineWidth(1, shortSide: 1000))
        let curve = ArrowGeometry.Curve(
            start: CGPoint(x: 100, y: 500), through: CGPoint(x: 500, y: 500), end: CGPoint(x: 900, y: 500))
        let shape = try #require(ArrowGeometry.shape(.line, curve: curve, lineWidth: lineWidth))
        let halo = max(shape.width * 0.14, 1)
        #expect(halo >= 4, "The edge is wide enough to hold a pixel that is not blended")
        let y = Int((500 - shape.strokeWidth / 2 - halo / 2).rounded())
        let grid = PixelGrid(try Renderer.render(document))
        #expect(isBlue(grid.pixel(400, 500)), "The edge never changes the arrow's own color")
        return grid.pixel(400, y)
    }

    private func matches(_ pixel: (r: Int, g: Int, b: Int, a: Int), _ rgb: UInt32) -> Bool {
        abs(pixel.r - Int((rgb >> 16) & 0xFF)) <= 3 && abs(pixel.g - Int((rgb >> 8) & 0xFF)) <= 3
            && abs(pixel.b - Int(rgb & 0xFF)) <= 3 && pixel.a == 255
    }

    @Test func aCustomEdgeIsDrawnInItsColor() throws {
        let pixel = try edgePixel(.custom(rgb: 0x2CF55E))
        #expect(matches(pixel, 0x2CF55E), "The edge is the picked green, not \(pixel)")
    }

    @Test func noEdgeKeepsTheContrastingEdge() throws {
        let pixel = try edgePixel(nil)
        #expect(matches(pixel, ArrowRenderer.contrast(of: RedactTint.blue.rgb)), "White under blue, not \(pixel)")
    }

    /// The edge under the tint is what keeps a dark arrow readable on a dark picture.
    @Test func aDarkArrowGetsALightEdgeAndALightArrowADarkOne() {
        #expect(ArrowRenderer.contrast(of: RedactTint.ink.rgb) == 0xFFFFFF)
        #expect(ArrowRenderer.contrast(of: RedactTint.coral.rgb) == 0xFFFFFF)
        #expect(ArrowRenderer.contrast(of: RedactTint.white.rgb) == 0x1C1C1E)
    }

    @Test func aShotWithNoArrowsIsRenderedAsBefore() throws {
        let plain = RenderFixture.document(width: 200, height: 200)
        let image = try MarkRenderer.marked(
            plain.activeImage.source.cgImage, strokes: [], arrows: [], notes: [], crop: plain.activeImage.crop,
            shortSide: 200,
            size: PixelSize(width: 50, height: 50))
        #expect(image === plain.activeImage.source.cgImage, "With nothing to draw the pixels are not copied")
    }
}
