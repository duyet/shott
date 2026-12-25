import CoreGraphics
import Foundation
import Testing
@testable import Shott

@Suite(.serialized)
struct OCRTests {
    private func normalized(_ items: [RecognizedItem]) -> String {
        items.compactMap { if case .text(let s) = $0 { s } else { nil } }
            .joined(separator: " ").lowercased()
    }

    private func recognizeLogged(_ image: CGImage, _ label: String) async throws -> [RecognizedItem] {
        let rect = PixelRect(x: 0, y: 0, width: image.width, height: image.height)
        do {
            let items = try await TextFinder.recognize(in: image, rect: rect)
            print("ocr \(label) items=\(items)")
            return items
        } catch {
            print("ocr \(label) error=\(error) nsError=\(error as NSError)")
            throw error
        }
    }

    @Test func readsTheTextFixture() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 200, fontSize: 96)
        let text = normalized(try await recognizeLogged(image, "text"))
        #expect(text.contains("hello"))
        #expect(text.contains("shot"))
        #expect(text.contains("123"))
    }

    @Test func wordBoxesLandInsideTheRegionInFullImageCoordinates() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 400, fontSize: 96)
        let region = PixelRect(x: 20, y: 20, width: 860, height: 200)
        let boxes = try await TextFinder.wordBoxes(in: image, rect: region)
        let whole = try await TextFinder.wordBoxes(in: image, rect: PixelRect(x: 0, y: 0, width: 900, height: 400))
        print("ocr wordBoxes=\(boxes) whole=\(whole)")
        #expect(boxes.count == 3)
        #expect(whole.count == 3)
        for (a, b) in zip(boxes, whole) {
            #expect(abs(a.x - b.x) <= 12 && abs(a.y - b.y) <= 12)
        }
        for box in boxes {
            #expect(box.x >= region.x && box.y >= region.y)
            #expect(box.x + box.width <= region.x + region.width && box.y + box.height <= region.y + region.height)
        }
    }

    /// A Hide box that ends in the middle of a word used to read only the half inside it, so the other half stayed
    /// legible after the burn. The word's box is kept whole.
    @Test func aRectThatCutsAWordGetsTheWholeWord() async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 96)
        let all = try await TextFinder.wordBoxes(
            in: image, rect: PixelRect(x: 0, y: 0, width: image.width, height: image.height))
        let word = try #require(all.sorted { $0.x < $1.x }.dropFirst().first)
        let cut = PixelRect(x: word.x - 40, y: word.y, width: 40 + word.width / 2, height: word.height)
        let boxes = try await TextFinder.wordBoxes(in: image, rect: cut)
        print("ocr cut word=\(word) cut=\(cut) boxes=\(boxes)")
        let found = try #require(boxes.first { abs($0.x - word.x) <= 16 })
        #expect(found.x + found.width >= word.x + word.width - 16, "The half outside the rect is covered too")
    }

    /// Vision read en-US only, so a text box over a line of Japanese with a number in it found the number alone and
    /// shrank to it. With the language detected, the box covers the whole line.
    @Test func aTextBoxOverMixedScriptCoversTheWholeLine() async throws {
        let image = Fixtures.text(["東京タワー 2026"], width: 1000, height: 200, fontSize: 80)
        let full = PixelRect(x: 0, y: 0, width: image.width, height: image.height)
        let boxes = try await TextFinder.wordBoxes(in: image, rect: full)
        print("ocr mixed boxes=\(boxes)")
        #expect(!boxes.isEmpty)
        let left = try #require(boxes.map(\.x).min())
        #expect(left < image.width / 4, "The Japanese part should be read, not only the number")
    }

    /// Copy words reads whole lines of text, and the code beside them is taller than a line.
    @Test func aCodeOutsideTheTextIsReadInItsOwnArea() async throws {
        let image = Fixtures.qr("https://example.com")
        let strip = PixelRect(x: 0, y: 0, width: image.width, height: 30)
        let whole = PixelRect(x: 0, y: 0, width: image.width, height: image.height)
        #expect(
            try await TextFinder.recognize(in: image, rect: strip, codes: whole)
                == [.code(payload: "https://example.com")])
    }

    @Test func decodesTheQRCodePayloadFirst() async throws {
        let image = Fixtures.qr("https://example.com")
        let items = try await recognizeLogged(image, "qr")
        #expect(items.first == .code(payload: "https://example.com"))
    }

    @Test func emptyRegionThrows() async {
        let image = Fixtures.solid(width: 20, height: 20, (255, 255, 255))
        await #expect(throws: TextFinderError.emptyRegion) {
            _ = try await TextFinder.wordBoxes(in: image, rect: PixelRect(x: 100, y: 100, width: 10, height: 10))
        }
    }

    @Test(arguments: RedactStyle.allCases)
    func hiddenWordsAreNoLongerFound(style: RedactStyle) async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 200, fontSize: 72)
        let full = PixelRect(x: 0, y: 0, width: image.width, height: image.height)
        let boxes = try await TextFinder.wordBoxes(in: image, rect: full)
        #expect(!boxes.isEmpty)

        let erased = try Redactor.apply([Redaction(rect: full, style: style, target: .text(boxes: boxes))], to: image)
        let after = try await recognizeLogged(erased, "after-\(style.rawValue)")
        let text = normalized(after)
        #expect(!text.contains("hello"))
        #expect(!text.contains("shot"))
        #expect(!text.contains("123"))
        let leftover = try await TextFinder.wordBoxes(in: erased, rect: full)
        #expect(leftover.isEmpty)
    }

    @Test(arguments: [RedactStyle.blur, .pixelate])
    func anAreaBoxAroundALineHidesItAtTheWeakestStrength(style: RedactStyle) async throws {
        let image = Fixtures.text(["Hello Shott 123"], width: 900, height: 200, fontSize: 72)
        let size = PixelSize(width: image.width, height: image.height)
        let boxes = try await TextFinder.wordBoxes(in: image, rect: PixelRect(size))
        let line = try #require(Redactor.outline(of: boxes, in: size))

        let hidden = try Redactor.apply([Redaction(rect: line, style: style, strength: 0)], to: image)
        let text = normalized(try await recognizeLogged(hidden, "weakest-\(style.rawValue)"))
        #expect(!text.contains("hello"))
        #expect(!text.contains("shot"))
        #expect(!text.contains("123"))
    }

    @Test func sensitiveBoxesCoverTheEmailLineOnly() async throws {
        let image = Fixtures.text(
            ["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)
        let boxes = try await TextFinder.sensitiveBoxes(in: image)
        print("ocr sensitive=\(boxes)")
        #expect(boxes.count == 1)
        let box = try #require(boxes.first)
        #expect(box.y > 320 / 3, "The box should sit on the second line, not the greeting")
        #expect(box.x > 100, "Only the address is boxed, not the word before it")
    }

    @Test func textHideOnA1179x800RegionIsFast() async throws {
        let lines = [
            "Hello Shott 123", "Account balance 4,512.30", "Send to jane@example.com", "Card ending 4242 exp 09/29",
            "Meeting at 10:30 tomorrow", "Invoice 2026-0042 paid", "Order shipped Monday", "Thanks for your purchase",
        ]
        let image = Fixtures.text(lines, width: 1179, height: 800, fontSize: 56)
        let region = PixelRect(x: 0, y: 0, width: 1179, height: 800)
        func milliseconds(_ duration: Duration) -> Double {
            Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
        }
        var ocrSamples: [Double] = []
        var burnSamples: [Double] = []
        var wordCount = 0
        for _ in 0..<5 {
            let start = ContinuousClock.now
            let boxes = try await TextFinder.wordBoxes(in: image, rect: region)
            let found = ContinuousClock.now
            _ = try Redactor.apply([Redaction(rect: region, style: .blur, target: .text(boxes: boxes))], to: image)
            ocrSamples.append(milliseconds(found - start))
            burnSamples.append(milliseconds(ContinuousClock.now - found))
            wordCount = boxes.count
        }
        let ocr = ocrSamples.sorted()[2]
        let burn = burnSamples.sorted()[2]
        print("perf texthide ocr_ms=\(Int(ocr.rounded())) burn_ms=\(Int(burn.rounded())) words=\(wordCount)")
        #expect(wordCount > 0)
        // Burning every word box in is Shott's own work. This is an unoptimized test build on a shared runner
        // (about 0.4-0.5 s); the hand-written blur this replaced took 4.4 s.
        #expect(burn < 1000)
        // Vision runs on the CPU in a CI simulator, several times slower than on an iPhone. This ceiling catches
        // a runaway (a second pass, the whole image instead of the box), not normal runner speed.
        #expect(ocr < 10000)
    }
}

struct TextJoinTests {
    @Test func joinsHardWrappedLinesWithSpaces() {
        #expect(TextJoin.joinLines("one two\nthree four") == "one two three four")
    }

    @Test func keepsBlankLineParagraphBreaks() {
        #expect(TextJoin.joinLines("a\nb\n\nc\nd") == "a b\n\nc d")
    }

    @Test func collapsesDoubleSpacesAndExtraBlankLines() {
        #expect(TextJoin.joinLines("  a   b \n  c\n\n\n\nd  ") == "a b c\n\nd")
    }

    @Test func handlesWindowsLineEndingsAndEmptyInput() {
        #expect(TextJoin.joinLines("a\r\nb\r\n\r\nc") == "a b\n\nc")
        #expect(TextJoin.joinLines("") == "")
    }
}
