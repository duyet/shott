import CoreGraphics
import Testing
@testable import Shott

/// When a box changes, the kept shot is burned in again only where the change can reach
/// (`Redactor.apply(_:to:from:)`). What it hides must not depend on that: every result here is held, byte for byte,
/// to a whole burn of the same boxes.
struct IncrementalBurnTests {
    private static func area(
        _ x: Int, _ y: Int, _ width: Int, _ height: Int, _ style: RedactStyle, tint: RedactTint = .gray,
        strength: Double = 1
    ) -> Redaction {
        Redaction(
            rect: PixelRect(x: x, y: y, width: width, height: height), style: style, tint: tint, strength: strength)
    }

    /// A text box over two words on one line inside `rect`.
    private static func words(_ rect: PixelRect, _ style: RedactStyle, tint: RedactTint = .gray) -> Redaction {
        let width = max(4, rect.width / 3), height = max(4, rect.height - 4)
        return Redaction(
            rect: rect, style: style,
            target: .text(boxes: [
                PixelRect(x: rect.x + 2, y: rect.y + 2, width: width, height: height),
                PixelRect(x: rect.x + rect.width / 2, y: rect.y + 2, width: width, height: height),
            ]), tint: tint)
    }

    private static func moved(_ redaction: Redaction, dx: Int, dy: Int) -> Redaction {
        func move(_ rect: PixelRect) -> PixelRect {
            PixelRect(x: rect.x + dx, y: rect.y + dy, width: rect.width, height: rect.height)
        }
        var result = redaction
        result.rect = move(redaction.rect)
        if case .text(let boxes) = redaction.target { result.target = .text(boxes: boxes.map(move)) }
        return result
    }

    /// A light page with dark marks, so erase finds a flat ground around most boxes.
    private static func page(width: Int, height: Int) -> CGImage {
        Fixtures.image(width: width, height: height) { x, y in
            (x / 6 + y / 4) % 11 == 0 ? (30, 40, 60) : (244, 240, 232)
        }
    }

    /// Each list is burned from the burn of the list before it, and must be the whole burn of itself.
    private static func expectChain(_ lists: [[Redaction]], on image: CGImage, _ label: String) throws {
        var kept = Redactor.Burn(image: try Redactor.apply(lists[0], to: image), redactions: lists[0])
        for (index, list) in lists.enumerated().dropFirst() {
            let part = try Redactor.apply(list, to: image, from: kept)
            let whole = try Redactor.apply(list, to: image)
            #expect(Fixtures.pixels(part) == Fixtures.pixels(whole), "\(label), step \(index)")
            kept = Redactor.Burn(image: part, redactions: list)
        }
    }

    private static var pictures: [(name: String, image: CGImage)] {
        [("noise", Fixtures.noise(width: 240, height: 180)), ("page", page(width: 240, height: 180))]
    }

    /// One box of each style: added, moved, recolored, softened, resized and deleted.
    @Test(arguments: RedactStyle.allCases)
    func oneBoxAddedMovedChangedAndDeleted(style: RedactStyle) throws {
        let box = Self.area(60, 50, 70, 40, style)
        var tinted = Self.moved(box, dx: 9, dy: -6)
        tinted.tint = .coral
        var soft = tinted
        soft.strength = 0
        var wide = soft
        wide.rect.width += 40
        let lists = [[], [box], [Self.moved(box, dx: 9, dy: -6)], [tinted], [soft], [wide], []]
        for picture in Self.pictures { try Self.expectChain(lists, on: picture.image, "\(style) on \(picture.name)") }
    }

    /// A text box of each style, beside an area box it does not touch: its style, its words and then the far box
    /// change.
    @Test(arguments: RedactStyle.allCases)
    func aTextBoxChangesBesideAFarBox(style: RedactStyle) throws {
        let text = Self.words(PixelRect(x: 30, y: 40, width: 120, height: 24), style, tint: .blue)
        let far = Self.area(150, 120, 60, 40, .pixelate)
        var others: [[Redaction]] = [[far], [text, far]]
        for other in RedactStyle.allCases {
            var changed = text
            changed.style = other
            others.append([changed, far])
        }
        others.append([Self.moved(text, dx: 14, dy: 30), far])
        others.append([Self.moved(text, dx: 14, dy: 30), Self.moved(far, dx: -20, dy: 0)])
        others.append([Self.moved(far, dx: -20, dy: 0)])
        for picture in Self.pictures { try Self.expectChain(others, on: picture.image, "\(style) on \(picture.name)") }
    }

    /// Boxes over one another are burned in order, so a change to one under or over the others must make all of
    /// them again: the one on top blurs what the one under it left.
    @Test func boxesOverOneAnotherAreMadeAgainInOrder() throws {
        let under = Self.area(40, 40, 100, 60, .pixelate)
        let middle = Self.area(90, 60, 90, 70, .blur, tint: .coral)
        let over = Self.area(120, 30, 60, 60, .erase)
        let apart = Self.area(10, 140, 40, 30, .solid, tint: .ink)
        var restyled = middle
        restyled.style = .solid
        let lists = [
            [under, middle, over, apart],
            [Self.moved(under, dx: 6, dy: 4), middle, over, apart],
            [Self.moved(under, dx: 6, dy: 4), middle, Self.moved(over, dx: -12, dy: 8), apart],
            [Self.moved(under, dx: 6, dy: 4), restyled, Self.moved(over, dx: -12, dy: 8), apart],
            [Self.moved(under, dx: 6, dy: 4), Self.moved(over, dx: -12, dy: 8), apart],
            [Self.moved(over, dx: -12, dy: 8), Self.moved(under, dx: 6, dy: 4), apart],
            [apart, Self.moved(over, dx: -12, dy: 8)],
        ]
        for picture in Self.pictures { try Self.expectChain(lists, on: picture.image, picture.name) }
    }

    /// Erase reads a ring three pixels wide around its box, and a rounded band one pixel beside it. A box two
    /// pixels from such a box changes what it reads without touching it, so it is made again too.
    @Test func aBoxBesideAnEraseOrABandMakesItAgain() throws {
        let solid = Self.area(50, 60, 40, 30, .solid, tint: .ink)
        let erase = Self.area(92, 60, 50, 30, .erase)
        let band = Self.words(PixelRect(x: 60, y: 96, width: 120, height: 20), .blur)
        var recolored = solid
        recolored.tint = .coral
        let lists = [
            [solid, erase, band],
            [recolored, erase, band],
            [Self.moved(recolored, dx: 1, dy: 0), erase, band],
            [erase, band],
            [erase, band, solid],
        ]
        for picture in Self.pictures { try Self.expectChain(lists, on: picture.image, picture.name) }
    }

    /// Boxes on the edges of the picture and partly past them, where erase has nothing beside it.
    @Test func boxesOnTheEdgesOfThePicture() throws {
        for style in RedactStyle.allCases {
            let corner = Self.area(-10, -8, 50, 40, style)
            let right = Self.area(200, 70, 80, 50, style, tint: .blue)
            let bottom = Self.words(PixelRect(x: 80, y: 160, width: 100, height: 26), style)
            let lists = [
                [corner], [corner, right], [corner, right, bottom],
                [Self.moved(corner, dx: 10, dy: 8), right, bottom],
                [Self.moved(corner, dx: 10, dy: 8), Self.moved(right, dx: 30, dy: 0), bottom],
                [Self.moved(right, dx: 30, dy: 0), Self.moved(bottom, dx: 0, dy: 10)],
            ]
            for picture in Self.pictures {
                try Self.expectChain(lists, on: picture.image, "\(style) on \(picture.name)")
            }
        }
    }

    /// Sixty steps of boxes added, moved, changed, reordered and deleted at random, from a fixed seed.
    @Test func aLongRunOfChanges() throws {
        var state: UInt64 = 20_261_209
        func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
        func box() -> Redaction {
            let rect = PixelRect(x: next(200) - 10, y: next(150) - 10, width: 6 + next(80), height: 6 + next(60))
            let style = RedactStyle.allCases[next(RedactStyle.allCases.count)]
            let tint = RedactTint.presets[next(RedactTint.presets.count)]
            if next(4) == 0 { return Self.words(rect, style, tint: tint) }
            return Redaction(rect: rect, style: style, tint: tint, strength: Double(next(5)) / 4)
        }
        var boxes: [Redaction] = []
        var lists: [[Redaction]] = [[]]
        for _ in 0..<60 {
            switch boxes.isEmpty ? 0 : next(6) {
            case 0, 1:
                boxes.insert(box(), at: next(boxes.count + 1))
            case 2:
                let index = next(boxes.count)
                boxes[index] = Self.moved(boxes[index], dx: next(41) - 20, dy: next(41) - 20)
            case 3:
                let index = next(boxes.count)
                boxes[index].style = RedactStyle.allCases[next(RedactStyle.allCases.count)]
                boxes[index].strength = Double(next(5)) / 4
            case 4:
                boxes.swapAt(next(boxes.count), next(boxes.count))
            default:
                boxes.remove(at: next(boxes.count))
            }
            lists.append(boxes)
        }
        for picture in Self.pictures { try Self.expectChain(lists, on: picture.image, picture.name) }
    }

    /// Through the renderer, with a crop and a turned picture: the render after a changed box is the render with no
    /// cache, and the cache burned in part, not the whole shot.
    @Test(arguments: [0, 1])
    func aRenderAfterAChangedBoxIsTheRenderWithNoCache(quarters: Int) throws {
        var document = ShotDocument(source: SourceImage(Self.page(width: 240, height: 180)), backdrop: Backdrop())
        document.activeImage.quarters = quarters
        let turned = Orientation.size(document.activeImage.source.pixelSize, quarters: quarters)
        document.activeImage.crop = PixelRect(x: 12, y: 10, width: turned.width - 30, height: turned.height - 24)
        document.activeImage.redactions = [
            Self.area(20, 20, 60, 40, .blur), Self.area(60, 40, 50, 50, .pixelate),
            Self.words(PixelRect(x: 30, y: 110, width: 90, height: 22), .erase), Self.area(0, 0, 30, 30, .solid),
        ]
        let cache = RenderCache()
        _ = try Renderer.render(document, cache: cache)
        #expect(cache.burns == 1 && cache.partBurns == 0)

        document.activeImage.redactions[0].rect.x += 7
        let moved = Fixtures.pixels(try Renderer.render(document, cache: cache))
        #expect(moved == Fixtures.pixels(try Renderer.render(document)))
        #expect(cache.burns == 2 && cache.partBurns == 1, "A moved box starts from the kept shot")

        document.activeImage.redactions.remove(at: 2)
        document.activeImage.redactions.append(Self.area(100, 90, 40, 40, .erase, tint: .coral))
        let swapped = Fixtures.pixels(try Renderer.render(document, cache: cache))
        #expect(swapped == Fixtures.pixels(try Renderer.render(document)))
        #expect(cache.partBurns == 2)

        document.activeImage.crop.width -= 10
        _ = try Renderer.render(document, cache: cache)
        #expect(cache.burns == 4 && cache.partBurns == 2, "A new crop is a whole burn")
    }
}
