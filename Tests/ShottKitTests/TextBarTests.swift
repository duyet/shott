import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// Blurred text hides under one soft bar per line, and an erase fills with the ground around it.
struct TextBarTests {
    @Test func wordsOnALineJoinIntoOneBarAndLinesStayApart() {
        let words = [
            PixelRect(x: 10, y: 10, width: 40, height: 20), PixelRect(x: 58, y: 11, width: 30, height: 20),
            PixelRect(x: 10, y: 60, width: 50, height: 20),
        ]
        let bars = Redactor.lineBars(words)
        #expect(bars.count == 2)
        #expect(bars.contains(PixelRect(x: 10, y: 10, width: 78, height: 21)))
        #expect(bars.contains(PixelRect(x: 10, y: 60, width: 50, height: 20)))
    }

    @Test func farApartWordsOnOneLineKeepTheirOwnBars() {
        // A gap wider than a word's height is a column break, not a space: the bar must not cover what is between.
        let bars = Redactor.lineBars([
            PixelRect(x: 0, y: 0, width: 30, height: 20), PixelRect(x: 200, y: 0, width: 30, height: 20),
        ])
        #expect(bars.count == 2)
    }

    @Test func blurredTextSitsUnderABarOfThePickedColor() throws {
        let image = Fixtures.solid(width: 200, height: 80, (255, 255, 255))
        let word = PixelRect(x: 40, y: 30, width: 120, height: 20)
        func center(_ tint: RedactTint) throws -> [UInt8] {
            let out = try Redactor.apply(
                [Redaction(rect: word, style: .blur, target: .text(boxes: [word]), tint: tint)], to: image)
            let pixels = Fixtures.pixels(out)
            let i = (40 * 200 + 100) * 4
            return Array(pixels[i..<(i + 3)])
        }
        let gray = try center(.gray)
        let coral = try center(.coral)
        // A light wash on white stays pale: the page shows through, and the picked color still shifts it.
        #expect(gray.allSatisfy { $0 > 160 && $0 < 240 })
        #expect(abs(Int(gray[0]) - Int(gray[2])) < 12, "Gray stays neutral")
        #expect(coral[0] > coral[2] + 40, "The coral wash is warm")
        #expect(coral[0] > gray[0])
        // Outside the padded bar nothing changes.
        let out = Fixtures.pixels(
            try Redactor.apply([Redaction(rect: word, style: .blur, target: .text(boxes: [word]))], to: image))
        #expect(Array(out[(5 * 200 + 5) * 4..<((5 * 200 + 5) * 4 + 3)]) == [255, 255, 255])
    }

    @Test func erasingTextInABubbleFillsWithTheBubbleColor() throws {
        // Glyphs on a flat bubble: the cleared line must be the bubble's own color, with no streaks from the words.
        let image = Fixtures.text(["Hello Shott"], width: 600, height: 160, fontSize: 72, background: (230, 230, 235))
        let line = PixelRect(x: 20, y: 30, width: 560, height: 100)
        let out = Fixtures.pixels(
            try Redactor.apply([Redaction(rect: line, style: .erase, target: .text(boxes: [line]))], to: image))
        let bar = Redactor.padded(line)
        for y in stride(from: max(bar.y, 0), to: min(bar.y + bar.height, 160), by: 5) {
            for x in stride(from: max(bar.x, 0), to: min(bar.x + bar.width, 600), by: 5) {
                let i = (y * 600 + x) * 4
                #expect(Array(out[i..<(i + 3)]) == [230, 230, 235], "pixel (\(x),\(y))")
            }
        }
    }

    @Test func editsSavedBeforeBarColorsOpenWithGray() throws {
        let saved = Redaction(rect: PixelRect(x: 1, y: 2, width: 3, height: 4), style: .blur, tint: .blue)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as! [String: Any]
        json.removeValue(forKey: "tint")
        json.removeValue(forKey: "strength")
        let old = try JSONDecoder().decode(Redaction.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.tint == .gray)
        #expect(old.strength == 1)
        #expect(old.rect == saved.rect)
    }

    /// The smear runs along the line only, so a dark row stays dark and a blue row stays blue. A flat bar would not.
    @Test func blurredTextKeepsTheLineAndTheGroundBehindIt() throws {
        let image = Fixtures.image(width: 200, height: 40) { _, y in
            if (12..<20).contains(y) { return (40, 90, 220) }
            if (4..<12).contains(y) { return (24, 24, 28) }
            return (255, 255, 255)
        }
        let word = PixelRect(x: 20, y: 4, width: 160, height: 16)
        let out = Fixtures.pixels(
            try Redactor.apply(
                [Redaction(rect: word, style: .blur, target: .text(boxes: [word]), tint: .gray)], to: image))
        func rgb(_ x: Int, _ y: Int) -> [UInt8] {
            let i = (y * 200 + x) * 4
            return Array(out[i..<(i + 3)])
        }
        let dark = rgb(100, 8)
        let blue = rgb(100, 16)
        let page = rgb(100, 2)
        #expect(Int(dark[0]) < Int(page[0]) - 40, "The dark row of the line stays darker than the page")
        #expect(Int(blue[2]) > Int(blue[0]) + 40, "The blue ground stays blue")
        #expect(abs(Int(dark[0]) - 24) < abs(Int(dark[0]) - 142), "Closer to the line than to a flat gray bar")
        #expect(rgb(5, 30) == [255, 255, 255], "Outside the bar the page is untouched")
    }
}
