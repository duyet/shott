import CoreGraphics
import Testing
@testable import Shott

struct RedactTests {
    private func redact(_ mode: RedactMode, _ rect: PixelRect, in image: CGImage) throws -> [UInt8] {
        try Fixtures.pixels(Redactor.apply([Redaction(rect: rect, mode: mode)], to: image))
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
        let block = max(8, min(rect.width, rect.height) / 6)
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

    @Test func pixelateOnASmallRegionIsCoarserThanItsFirstPass() throws {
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
        let firstPassBlocks = ((rect.width + 7) / 8) * ((rect.height + 7) / 8)
        #expect(colors.count <= firstPassBlocks / 2)
    }

    @Test func textOnlyLeavesPixelsOutsideTheBoxesByteIdentical() throws {
        let image = Fixtures.noise(width: 200, height: 100)
        let boxes = [PixelRect(x: 10, y: 10, width: 30, height: 20), PixelRect(x: 100, y: 50, width: 40, height: 20)]
        let before = Fixtures.pixels(image)
        let after = try redact(.textOnly(boxes: boxes), PixelRect(x: 0, y: 0, width: 200, height: 100), in: image)
        let inflated = boxes.map { PixelRect(x: $0.x - 2, y: $0.y - 2, width: $0.width + 4, height: $0.height + 4) }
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
}
