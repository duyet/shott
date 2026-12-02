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

    /// A text box hides only the words, in every style. Blur is the default, so it must leave nothing OCR can read.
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

    @Test func textHideOnA1179x800RegionIsFast() async throws {
        let lines = [
            "Hello Shott 123", "Account balance 4,512.30", "Send to jane@example.com", "Card ending 4242 exp 09/29",
            "Meeting at 10:30 tomorrow", "Invoice 2026-0042 paid", "Order shipped Monday", "Thanks for your purchase",
        ]
        let image = Fixtures.text(lines, width: 1179, height: 800, fontSize: 56)
        let region = PixelRect(x: 0, y: 0, width: 1179, height: 800)
        var samples: [Double] = []
        var wordCount = 0
        for _ in 0..<5 {
            let start = ContinuousClock.now
            let boxes = try await TextFinder.wordBoxes(in: image, rect: region)
            _ = try Redactor.apply([Redaction(rect: region, style: .blur, target: .text(boxes: boxes))], to: image)
            let elapsed = ContinuousClock.now - start
            samples.append(Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15)
            wordCount = boxes.count
        }
        let median = samples.sorted()[2]
        print(
            "perf texthide_ms=\(Int(median.rounded())) words=\(wordCount) samples=\(samples.map { Int($0.rounded()) })")
        #expect(wordCount > 0)
        #expect(median < 6000)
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
