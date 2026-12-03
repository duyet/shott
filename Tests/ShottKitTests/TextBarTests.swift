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

    /// Blurred text is one tidy band per line: the letters dissolve along the line, the rows blend into each other so
    /// no streak is left, the ground keeps its color, and the wash has rounded corners.
    @Test func blurredTextIsOneSmoothBandOnItsOwnGround() throws {
        let image = Fixtures.text(["Hello Shott"], width: 600, height: 160, fontSize: 72, background: (40, 90, 220))
        let word = PixelRect(x: 36, y: 44, width: 400, height: 64)
        let out = Fixtures.pixels(
            try Redactor.apply([Redaction(rect: word, style: .blur, target: .text(boxes: [word]))], to: image))
        let bar = Redactor.padded(word)
        func rgb(_ x: Int, _ y: Int) -> [Int] {
            let i = (y * 600 + x) * 4
            return out[i..<(i + 3)].map { Int($0) }
        }
        func step(_ a: [Int], _ b: [Int]) -> Int { zip(a, b).map { abs($0 - $1) }.max() ?? 0 }
        let middle = bar.y + bar.height / 2
        // Clear of the rounded ends, where the wash thins out on purpose.
        let columns = (bar.x + 40)..<(bar.x + bar.width - 40)

        var streak = 0
        for x in stride(from: columns.lowerBound, to: columns.upperBound, by: 7) {
            for y in (bar.y + 1)..<(bar.y + bar.height - 2) { streak = max(streak, step(rgb(x, y), rgb(x, y + 1))) }
        }
        #expect(streak <= 6, "Rows inside the band jump by \(streak): that is a streak")

        var letter = 0
        for x in columns.dropLast() { letter = max(letter, step(rgb(x, middle), rgb(x + 1, middle))) }
        #expect(letter <= 6, "The band changes by \(letter) along the line: a letter edge is left")

        let center = rgb(bar.x + 150, middle)
        #expect(center[2] > center[0] + 30, "The blue ground stays blue")
        #expect(rgb(bar.x + 150, bar.y + 2)[2] > center[2] + 10, "The line still reads as a darker band")

        #expect(rgb(bar.x, bar.y) == [40, 90, 220], "Outside the rounded corner the ground is back")
        #expect(rgb(bar.x + 60, bar.y)[0] > 65, "The straight edge carries the wash")
        #expect(rgb(bar.x - 3, middle) == [40, 90, 220], "Outside the band the ground is untouched")
        #expect(rgb(300, bar.y - 2) == [40, 90, 220])
    }
}
