import CoreGraphics
import Foundation
import Testing
@testable import Shott

struct RedactTests {
    private func redact(
        _ style: RedactStyle, _ rect: PixelRect, target: RedactTarget = .area, in image: CGImage
    ) throws -> [UInt8] {
        try Fixtures.pixels(Redactor.apply([Redaction(rect: rect, style: style, target: target)], to: image))
    }

    private func inside(_ x: Int, _ y: Int, _ r: PixelRect) -> Bool {
        x >= r.x && x < r.x + r.width && y >= r.y && y < r.y + r.height
    }

    @Test func noRedactionsReturnsTheSameImage() throws {
        let image = Fixtures.gradient(width: 40, height: 30)
        #expect(try Redactor.apply([], to: image) === image)
    }

    @Test func eraseOnGradientMatchesTheGradientWithinTwo() throws {
        let image = Fixtures.gradient(width: 200, height: 100)
        let rect = PixelRect(x: 50, y: 30, width: 100, height: 40)
        let before = Fixtures.pixels(image)
        let after = try redact(.erase, rect, in: image)
        for y in rect.y..<(rect.y + rect.height) {
            for x in rect.x..<(rect.x + rect.width) {
                for c in 0..<4 {
                    let i = (y * 200 + x) * 4 + c
                    #expect(abs(Int(after[i]) - Int(before[i])) <= 2, "pixel (\(x),\(y)) channel \(c)")
                }
            }
        }
    }

    @Test func eraseOnSolidWithTextGivesExactlyTheSolidColor() throws {
        let image = Fixtures.text(
            ["Hello Shott 123"], width: 600, height: 160, fontSize: 72, background: (200, 220, 240))
        let rect = PixelRect(x: 10, y: 10, width: 580, height: 140)
        let after = try redact(.erase, rect, in: image)
        for y in rect.y..<(rect.y + rect.height) {
            for x in rect.x..<(rect.x + rect.width) {
                let i = (y * 600 + x) * 4
                #expect(Array(after[i..<(i + 4)]) == [200, 220, 240, 255], "pixel (\(x),\(y))")
            }
        }
    }

    @Test func eraseTouchingTheImageEdgeUsesTheSidesThatExist() throws {
        let image = Fixtures.solid(width: 100, height: 60, (10, 20, 30))
        let rect = PixelRect(x: 0, y: 0, width: 50, height: 60)
        let after = try redact(.erase, rect, in: image)
        #expect(Array(after[0..<4]) == [10, 20, 30, 255])
        #expect(Array(after[(59 * 100 + 49) * 4..<((59 * 100 + 49) * 4 + 4)]) == [10, 20, 30, 255])
    }

    @Test func rectsOutsideOrEmptyChangeNothing() throws {
        let image = Fixtures.noise(width: 50, height: 40)
        let before = Fixtures.pixels(image)
        #expect(try redact(.erase, PixelRect(x: 200, y: 200, width: 10, height: 10), in: image) == before)
        #expect(try redact(.pixelate, PixelRect(x: 5, y: 5, width: 0, height: 10), in: image) == before)
    }

    @Test func rectsHangingOffTheImageAreClamped() throws {
        let image = Fixtures.gradient(width: 80, height: 60)
        let after = try redact(.pixelate, PixelRect(x: 60, y: 40, width: 100, height: 100), in: image)
        #expect(after.count == 80 * 60 * 4)
    }

    @Test func pixelateLeavesAtMostOneColorPerBlockAndTouchesNothingOutside() throws {
        let image = Fixtures.noise(width: 200, height: 120)
        let rect = PixelRect(x: 20, y: 10, width: 160, height: 100)
        let before = Fixtures.pixels(image)
        let after = try redact(.pixelate, rect, in: image)
        let block = PixelBuffer.pixelBlock(short: min(rect.width, rect.height), strength: 1)
        let blocks = ((rect.width + block - 1) / block) * ((rect.height + block - 1) / block)

        var colors = Set<[UInt8]>()
        for y in 0..<120 {
            for x in 0..<200 {
                let i = (y * 200 + x) * 4
                if inside(x, y, rect) {
                    colors.insert(Array(after[i..<(i + 4)]))
                } else {
                    #expect(Array(after[i..<(i + 4)]) == Array(before[i..<(i + 4)]))
                }
            }
        }
        #expect(colors.count <= blocks)
        #expect(colors.count > 1)
    }

    /// A small box keeps a few big blocks, not a mosaic of 8 pixel ones that could be read back.
    @Test func pixelateOnASmallRegionLeavesAFewBigBlocks() throws {
        let image = Fixtures.noise(width: 120, height: 80)
        let rect = PixelRect(x: 10, y: 10, width: 40, height: 30)
        let after = try redact(.pixelate, rect, in: image)
        var colors = Set<[UInt8]>()
        for y in rect.y..<(rect.y + rect.height) {
            for x in rect.x..<(rect.x + rect.width) {
                let i = (y * 120 + x) * 4
                colors.insert(Array(after[i..<(i + 4)]))
            }
        }
        let finestBlocks = ((rect.width + 7) / 8) * ((rect.height + 7) / 8)
        #expect(colors.count <= finestBlocks / 2)
    }

    /// A box drawn around one line of text is the smallest box a user makes, about 1.5 times as tall as the letters.
    /// Blocks a sixth of that height left the line readable. Two rows of blocks do not.
    @Test func pixelateOnALineOfTextLeavesTwoRowsOfBlocks() throws {
        let image = Fixtures.text(["Secret 4821"], width: 600, height: 160, fontSize: 72)
        // The capital letters span rows 50 to 102. The box adds a quarter of that above and below, as a text
        // box's outline does.
        let line = PixelRect(x: 27, y: 37, width: 430, height: 78)
        let after = try redact(.pixelate, line, in: image)
        func row(_ y: Int) -> [UInt8] { Array(after[((y * 600 + line.x) * 4)..<((y * 600 + line.x + line.width) * 4)]) }
        var rows = 1
        for y in (line.y + 1)..<(line.y + line.height) where row(y) != row(y - 1) { rows += 1 }
        #expect(rows <= 2, "\(rows) rows of blocks across one line of text still show its letters")
    }

    @Test(arguments: RedactStyle.allCases)
    func textTargetLeavesPixelsOutsideTheWordBoxesByteIdentical(style: RedactStyle) throws {
        let image = Fixtures.noise(width: 200, height: 100)
        let boxes = [PixelRect(x: 10, y: 10, width: 30, height: 20), PixelRect(x: 100, y: 50, width: 40, height: 20)]
        let before = Fixtures.pixels(image)
        let after = try redact(
            style, PixelRect(x: 0, y: 0, width: 200, height: 100), target: .text(boxes: boxes), in: image)
        let inflated = boxes.map(Redactor.padded)
        var changed = 0
        for y in 0..<100 {
            for x in 0..<200 {
                let i = (y * 200 + x) * 4
                let same = Array(after[i..<(i + 4)]) == Array(before[i..<(i + 4)])
                if inflated.contains(where: { inside(x, y, $0) }) {
                    if !same { changed += 1 }
                } else {
                    #expect(same, "pixel (\(x),\(y)) outside every box changed")
                }
            }
        }
        #expect(changed > 0)
    }

    @Test func blurSmoothsTheRectAndTouchesNothingOutside() throws {
        let image = Fixtures.noise(width: 200, height: 120)
        let rect = PixelRect(x: 20, y: 10, width: 160, height: 90)
        let before = Fixtures.pixels(image)
        let after = try redact(.blur, rect, in: image)

        func neighborDifference(_ pixels: [UInt8]) -> Double {
            var total = 0
            var count = 0
            for y in rect.y..<(rect.y + rect.height) {
                for x in rect.x..<(rect.x + rect.width - 1) {
                    let i = (y * 200 + x) * 4
                    total += abs(Int(pixels[i]) - Int(pixels[i + 4]))
                    count += 1
                }
            }
            return Double(total) / Double(count)
        }
        for y in 0..<120 {
            for x in 0..<200 where !inside(x, y, rect) {
                let i = (y * 200 + x) * 4
                #expect(Array(after[i..<(i + 4)]) == Array(before[i..<(i + 4)]), "pixel (\(x),\(y)) outside changed")
            }
        }
        // Noise differs by about 85 between neighbors. A blur strong enough to hide text leaves almost none.
        #expect(neighborDifference(before) > 50)
        #expect(neighborDifference(after) < 2)
    }

    @Test func blurHidesTextSoOCRCannotReadIt() throws {
        let image = Fixtures.text(
            ["Secret 4821"], width: 600, height: 160, fontSize: 72, background: (255, 255, 255))
        let rect = PixelRect(x: 0, y: 0, width: 600, height: 160)
        let blurred = try Redactor.apply([Redaction(rect: rect, style: .blur)], to: image)
        let pixels = Fixtures.pixels(blurred)
        // Dark text on white: after the blur no pixel is near black, so no glyph edge is left to read.
        var darkest = 255
        for i in stride(from: 0, to: pixels.count, by: 4) { darkest = min(darkest, Int(pixels[i])) }
        #expect(darkest > 150)
    }

    /// The finest setting still hides a line of text: under four rows of blocks across a box that hugs the line. A
    /// large box keeps blocks a sixth of its short side, and a lower strength makes them finer.
    @Test func pixelateStaysTooCoarseToReadAtEveryStrength() {
        let line = 72
        #expect(PixelBuffer.pixelBlock(short: line, strength: 1) * 2 >= line)
        #expect(PixelBuffer.pixelBlock(short: line, strength: 0) * 4 > line)
        #expect(PixelBuffer.pixelBlock(short: 600, strength: 1) == 100)
        #expect(PixelBuffer.pixelBlock(short: 600, strength: 0) == 60)
        #expect(PixelBuffer.pixelBlock(short: 600, strength: 0.5) < PixelBuffer.pixelBlock(short: 600, strength: 1))
        #expect(PixelBuffer.pixelBlock(short: 20, strength: 0) == 8, "Never finer than 8 pixels")
    }

    @Test func finerPixelateLeavesMoreBlocks() throws {
        let image = Fixtures.noise(width: 300, height: 300)
        let rect = PixelRect(x: 0, y: 0, width: 300, height: 300)
        func colors(_ strength: Double) throws -> Int {
            let out = try Redactor.apply([Redaction(rect: rect, style: .pixelate, strength: strength)], to: image)
            let px = Fixtures.pixels(out)
            return Set(stride(from: 0, to: px.count, by: 4).map { Array(px[$0..<($0 + 4)]) }).count
        }
        #expect(try colors(0.1) > colors(1))
    }

    /// The soft end of the strength slider is still a blur. At 0 the box used to be skipped, so a box drawn to hide
    /// something left every pixel as it was.
    @Test(arguments: [RedactTarget.area, .text(boxes: [PixelRect(x: 20, y: 20, width: 120, height: 40)])])
    func theSoftestBlurStillChangesWhatItCovers(target: RedactTarget) throws {
        let image = Fixtures.noise(width: 200, height: 100)
        let rect = PixelRect(x: 20, y: 20, width: 120, height: 40)
        let before = Fixtures.pixels(image)
        let out = Fixtures.pixels(
            try Redactor.apply([Redaction(rect: rect, style: .blur, target: target, strength: 0)], to: image))
        var changed = 0
        for y in 25..<55 {
            for x in 30..<130 where out[(y * 200 + x) * 4] != before[(y * 200 + x) * 4] { changed += 1 }
        }
        #expect(changed > 2000, "Only \(changed) of 3000 covered pixels changed")
    }

    /// A box drawn around one line of text is the smallest box a user makes. At the soft end of the slider the
    /// blur had a radius of a few pixels there, and the line stayed readable in the exported image.
    @Test func theSoftestAreaBlurLeavesNoStrokeOfALineOfText() throws {
        let image = Fixtures.text(["Secret 4821"], width: 600, height: 160, fontSize: 72)
        // The capital letters span rows 50 to 102. The box adds a quarter of that above and below, as a text
        // box's outline does.
        let line = PixelRect(x: 27, y: 37, width: 430, height: 78)
        let pixels = Fixtures.pixels(try Redactor.apply([Redaction(rect: line, style: .blur, strength: 0)], to: image))
        var darkest = 255
        for y in line.y..<(line.y + line.height) {
            for x in line.x..<(line.x + line.width) { darkest = min(darkest, Int(pixels[(y * 600 + x) * 4])) }
        }
        // Black text on white: with no pixel near black, no stroke is left to read.
        #expect(darkest > 150, "The darkest pixel is \(darkest)")
    }

    /// Auto-hide skips a detail that a box already hides. A text box hides only its words, so a detail that merely
    /// sits inside its outline is still visible and must get its own box.
    @Test func aTextBoxHidesItsWordsAndNothingElseInItsOutline() {
        let word = PixelRect(x: 10, y: 10, width: 80, height: 20)
        let other = PixelRect(x: 200, y: 10, width: 120, height: 20)
        let outline = PixelRect(x: 0, y: 0, width: 400, height: 40)
        let text = Redaction(rect: outline, style: .blur, target: .text(boxes: [word]))
        #expect(text.hides(word))
        #expect(!text.hides(other), "The outline covers it, the blur does not")
        #expect(Redaction(rect: outline, style: .blur).hides(other), "An area box hides all it covers")
    }

    /// Redact is a flat bar in the picked color: nothing of the covered pixels is left, and nothing outside changes.
    @Test func solidFillsTheBoxWithTheTintAndTouchesNothingOutside() throws {
        let image = Fixtures.noise(width: 100, height: 80)
        let rect = PixelRect(x: 10, y: 20, width: 50, height: 30)
        let before = Fixtures.pixels(image)
        let out = Fixtures.pixels(
            try Redactor.apply([Redaction(rect: rect, style: .solid, tint: .ink)], to: image))
        for y in 0..<80 {
            for x in 0..<100 {
                let i = (y * 100 + x) * 4
                if inside(x, y, rect) {
                    #expect(Array(out[i..<(i + 3)]) == [0x1C, 0x1C, 0x1E])
                } else {
                    #expect(Array(out[i..<(i + 4)]) == Array(before[i..<(i + 4)]))
                }
            }
        }
    }

    /// A text box's outline is its padded words together, so the box drawn on screen fits what it hides.
    @Test func outlineJoinsThePaddedWordsInsideTheImage() {
        let words = [PixelRect(x: 10, y: 10, width: 40, height: 20), PixelRect(x: 60, y: 12, width: 30, height: 16)]
        let outline = Redactor.outline(of: words, in: PixelSize(width: 200, height: 100))
        let padded = words.map(Redactor.padded)
        #expect(outline?.x == padded.map(\.x).min())
        #expect(outline?.y == padded.map(\.y).min())
        #expect(outline.map { $0.x + $0.width } == padded.map { $0.x + $0.width }.max())
        #expect(Redactor.outline(of: [], in: PixelSize(width: 10, height: 10)) == nil)
        let corner = Redactor.outline(
            of: [PixelRect(x: 0, y: 0, width: 8, height: 8)], in: PixelSize(width: 8, height: 8))
        #expect(corner == PixelRect(x: 0, y: 0, width: 8, height: 8), "The outline stays inside the image")
    }

    /// Saved edits keep their style: the new Redact style round-trips, and edits saved before it still open.
    @Test func everyStyleRoundTripsThroughASavedEdit() throws {
        for style in RedactStyle.allCases {
            let redaction = Redaction(rect: PixelRect(x: 1, y: 2, width: 3, height: 4), style: style, strength: 0.4)
            let decoded = try JSONDecoder().decode(Redaction.self, from: JSONEncoder().encode(redaction))
            #expect(decoded == redaction)
        }
        let old =
            #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","rect":{"x":0,"y":0,"width":4,"height":4},"#
            + #""style":"pixelate","target":{"area":{}}}"#
        let decoded = try JSONDecoder().decode(Redaction.self, from: Data(old.utf8))
        #expect(decoded.strength == 1, "An edit saved before strengths existed opens at full strength")
    }

    /// Redact on a text box hides only the lines, as a flat bar per line, so OCR finds nothing there.
    @Test func solidTextBarsAreFlat() throws {
        let image = Fixtures.noise(width: 200, height: 60)
        let word = PixelRect(x: 20, y: 20, width: 60, height: 16)
        let out = Fixtures.pixels(
            try Redactor.apply(
                [Redaction(rect: word, style: .solid, target: .text(boxes: [word]), tint: .coral)], to: image))
        let bar = Redactor.padded(word)
        var colors = Set<[UInt8]>()
        for y in bar.y..<(bar.y + bar.height) {
            for x in bar.x..<(bar.x + bar.width) {
                let i = (y * 200 + x) * 4
                colors.insert(Array(out[i..<(i + 3)]))
            }
        }
        #expect(colors == [[0xFF, 0x6B, 0x4A]])
    }
}
