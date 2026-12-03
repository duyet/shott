import CoreGraphics
import Testing
@testable import Shott

struct RedactRegionTests {
    private let bounds = PixelRect(x: 0, y: 0, width: 200, height: 100)

    @Test func theRegionIsTheBoxesWithTheMarginAroundThem() {
        let box = Redaction(rect: PixelRect(x: 50, y: 30, width: 40, height: 20), style: .solid)
        let region = Redactor.affectedRegion([box], in: bounds)
        #expect(region == PixelRect(x: 46, y: 26, width: 48, height: 28))

        let near = Redaction(rect: PixelRect(x: 2, y: 90, width: 20, height: 30), style: .solid)
        #expect(Redactor.affectedRegion([near], in: bounds) == PixelRect(x: 0, y: 86, width: 26, height: 14))
    }

    @Test func aTextBoxReachesPastItsWordsByThePadding() {
        let word = PixelRect(x: 50, y: 40, width: 40, height: 40)
        let text = Redaction(rect: word, style: .blur, target: .text(boxes: [word]))
        // The word's own margin is 10, then the region's 4.
        #expect(Redactor.affectedRegion([text], in: bounds) == PixelRect(x: 36, y: 26, width: 68, height: 68))
    }

    @Test func boxesFarApartShareOneRegionAndNothingOutsideMeansNoRegion() {
        let a = Redaction(rect: PixelRect(x: 10, y: 10, width: 10, height: 10), style: .solid)
        let b = Redaction(rect: PixelRect(x: 150, y: 70, width: 10, height: 10), style: .solid)
        #expect(Redactor.affectedRegion([a, b], in: bounds) == PixelRect(x: 6, y: 6, width: 158, height: 78))

        let outside = Redaction(rect: PixelRect(x: 300, y: 300, width: 10, height: 10), style: .solid)
        #expect(Redactor.affectedRegion([outside], in: bounds) == nil)
        let empty = Redaction(
            rect: PixelRect(x: 0, y: 0, width: 10, height: 10), style: .blur, target: .text(boxes: []))
        #expect(Redactor.affectedRegion([empty], in: bounds) == nil)
    }

    private func wholeImage(_ redactions: [Redaction], _ image: CGImage) throws -> [UInt8] {
        var buffer = try #require(PixelBuffer(image))
        Redactor.burn(redactions, into: &buffer)
        return Fixtures.pixels(try #require(buffer.makeImage()))
    }

    /// Editing a part of the image must give the same pixels as editing the whole of it, also where a box touches an
    /// edge of the image, which erase treats as having nothing beside it.
    @Test func editingOnlyTheRegionGivesWhatEditingTheWholeImageGives() throws {
        let image = Fixtures.noise(width: 120, height: 90)
        let rects = [
            PixelRect(x: 30, y: 25, width: 40, height: 20), PixelRect(x: 0, y: 10, width: 30, height: 20),
            PixelRect(x: 90, y: 60, width: 60, height: 50),
        ]
        for style in RedactStyle.allCases {
            for rect in rects {
                let redactions = [Redaction(rect: rect, style: style, tint: .coral)]
                let part = Fixtures.pixels(try Redactor.apply(redactions, to: image))
                #expect(part == (try wholeImage(redactions, image)), "\(style) \(rect)")
            }
        }
    }

    @Test func textBarsInTheRegionGiveWhatTheWholeImageGives() throws {
        let image = Fixtures.noise(width: 120, height: 90)
        let words = [PixelRect(x: 20, y: 30, width: 30, height: 12), PixelRect(x: 56, y: 32, width: 24, height: 12)]
        for style in RedactStyle.allCases {
            let redactions = [
                Redaction(
                    rect: PixelRect(x: 20, y: 30, width: 60, height: 14), style: style, target: .text(boxes: words))
            ]
            let part = Fixtures.pixels(try Redactor.apply(redactions, to: image))
            #expect(part == (try wholeImage(redactions, image)), "\(style)")
        }
    }
}
