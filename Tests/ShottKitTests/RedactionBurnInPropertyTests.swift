import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// Redaction burn-in, checked on the real renderer (`Renderer.render(_:maxPixel:)`) with generated edits.
///
/// Harm guarded: a shared screenshot shows a secret the user hid under a box.
///
/// Each case is a `ShotDocument` built from seeded noise: one to three screenshots of 40 to 240 pixels a side (RGBA,
/// BGRA, RGBX or gray), turned 0 to 3 times, cropped or not, with or without a backdrop, in any arrangement, with up to
/// three boxes per screenshot of every `RedactStyle`, strength and tint, Area or Text (OCR word boxes inside the box),
/// placed anywhere: inside the crop, across its edges, on the picture's edges, partly or wholly outside. About one case
/// in seven is malformed on purpose: an empty or out-of-bounds crop, a box with no size, a turn count outside 0...3, a
/// tiny `maxPixel`.
///
/// P1 Coverage: inside every box, where it lands in the output, almost every pixel differs from the same edit rendered
/// with no boxes, and a solid box shows its tint.
/// P2 Non-interference: two pictures that differ only under a solid or erase box render to the same bytes.
/// P3 Fail closed: every case either throws a `RedactorError` or `RasterError` or returns an image that keeps P1 and
/// P2. A well-formed case must not throw at all (reported as THROW).
///
/// The oracle never asks the renderer where a box goes. From `Layout.composition` it takes only where each card lands
/// (`imageRect`, `cardRect`, `rotation`: the layout arithmetic is trusted here, not verified). The rest it works out
/// from the document: the crop clamped to the turned picture, a word's padding, the crop-to-card scale, the tilt about
/// the card's center, the output scale, and, for P2, where each source pixel lands after the turn.
///
/// Edge band: an output pixel whose center lies within 2.5 output pixels of a box's or the crop's edge is not checked,
/// since resampling and anti-aliasing mix it with its neighbors. "Almost every" allows 1 pixel in 50, plus one, to
/// match by chance (gray noise matches a blur about 1 time in 256). A solid box's tint is checked byte-exact when one
/// screenshot with no backdrop comes out at its own size, and otherwise to within 2 levels, 4 more pixels in. Pixels
/// under a later card are skipped. Backdrops here have no shadow and no rounded corners.
///
/// Replay: a failure line names the seed and the case. On a Mac, `TEST_RUNNER_SHOTT_PBT_SEED=<seed>
/// TEST_RUNNER_SHOTT_PBT_CASES=<case + 1>`; on CI, put the seed in `defaultSeeds` and the count in `defaultCases` on a
/// scratch branch. See `.claude/skills/verify-redaction-burn-in/SKILL.md`.
struct RedactionBurnInPropertyTests {
    static let defaultSeeds: [UInt64] = [0x5EED_0001, 0xC0FF_EE42, 0x2026_1210]
    static let defaultCases = 40

    /// xcodebuild hands the test runner `TEST_RUNNER_SHOTT_PBT_SEED` as `SHOTT_PBT_SEED`.
    static var seeds: [UInt64] {
        guard let text = ProcessInfo.processInfo.environment["SHOTT_PBT_SEED"], let seed = parseSeed(text) else {
            return defaultSeeds
        }
        return [seed]
    }

    static var caseCount: Int {
        guard let text = ProcessInfo.processInfo.environment["SHOTT_PBT_CASES"], let count = Int(text) else {
            return defaultCases
        }
        return max(count, 1)
    }

    static func parseSeed(_ text: String) -> UInt64? {
        let plain = text.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "_", with: "")
        if plain.hasPrefix("0x") { return UInt64(plain.dropFirst(2), radix: 16) }
        return UInt64(plain)
    }

    /// The seed of case `index` of a run, so one case replays from the run's seed and its index.
    static func caseSeed(_ seed: UInt64, _ index: Int) -> UInt64 {
        seed &+ UInt64(index) &* 0x9E37_79B9_7F4A_7C15
    }

    @Test(arguments: RedactionBurnInPropertyTests.seeds)
    func generatedEditsHideEveryBox(seed: UInt64) {
        var report = BurnReport(run: "seed=\(hex(seed))")
        let count = Self.caseCount
        for index in 0..<count {
            let caseSeed = Self.caseSeed(seed, index)
            var rng = BurnRandom(seed: caseSeed)
            let made = Generator.makeCase(&rng, seed: caseSeed)
            Checker.check(
                made, tag: "seed=\(hex(seed)) case=\(index)",
                replay: "SHOTT_PBT_SEED=\(hex(seed)) SHOTT_PBT_CASES=\(index + 1)", into: &report)
        }
        report.finish(requireReach: count >= 20)
    }

    /// Hand-made cases that always run: a crop offset under a turn, an erase over the whole crop, a tilted cascade
    /// and a scaled row.
    @Test func anchorEditsHideEveryBox() {
        var report = BurnReport(run: "anchors")
        for (name, made) in Anchors.all() {
            Checker.check(made, tag: "anchor=\(name)", replay: "Anchors.\(name) in this file", into: &report)
        }
        report.finish(requireReach: false)
    }
}

// MARK: - Seeded random numbers

/// SplitMix64: one 64-bit state, the same numbers on every machine.
private struct BurnRandom {
    var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// low...high, or low when the range is empty.
    mutating func int(_ low: Int, _ high: Int) -> Int {
        guard high > low else { return low }
        return low + Int(next() % UInt64(high - low + 1))
    }

    mutating func unit() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }

    mutating func double(_ low: Double, _ high: Double) -> Double { low + (high - low) * unit() }

    mutating func chance(_ probability: Double) -> Bool { unit() < probability }

    mutating func pick<T>(_ items: [T]) -> T { items[int(0, items.count - 1)] }
}

// MARK: - Cases

private enum PixelFormat: String {
    case rgba, bgra, rgbx, gray
}

/// One screenshot's pixels, kept so P2 can change some and build the picture again.
private struct BurnSource {
    var width: Int
    var height: Int
    var format: PixelFormat
    /// Three bytes a pixel, row 0 at the top. A gray picture takes the first of each three.
    var rgb: [UInt8]

    static func noise(width: Int, height: Int, format: PixelFormat, _ rng: inout BurnRandom) -> BurnSource {
        var rgb = [UInt8](repeating: 0, count: width * height * 3)
        var index = 0
        while index < rgb.count {
            var word = rng.next()
            for _ in 0..<8 where index < rgb.count {
                rgb[index] = UInt8(truncatingIfNeeded: word)
                word >>= 8
                index += 1
            }
        }
        return BurnSource(width: width, height: height, format: format, rgb: rgb)
    }

    func cgImage() -> CGImage {
        let count = width * height
        var bytes: [UInt8]
        let bitsPerPixel: Int
        let space: CGColorSpace
        let info: UInt32
        switch format {
        case .gray:
            bytes = (0..<count).map { rgb[$0 * 3] }
            bitsPerPixel = 8
            space = CGColorSpaceCreateDeviceGray()
            info = CGImageAlphaInfo.none.rawValue
        case .rgba, .bgra, .rgbx:
            bytes = [UInt8](repeating: 255, count: count * 4)
            for pixel in 0..<count {
                let red = rgb[pixel * 3]
                let blue = rgb[pixel * 3 + 2]
                bytes[pixel * 4] = format == .bgra ? blue : red
                bytes[pixel * 4 + 1] = rgb[pixel * 3 + 1]
                bytes[pixel * 4 + 2] = format == .bgra ? red : blue
            }
            bitsPerPixel = 32
            space = CGColorSpace(name: CGColorSpace.sRGB)!
            switch format {
            case .rgba: info = CGImageAlphaInfo.premultipliedLast.rawValue
            case .rgbx: info = CGImageAlphaInfo.noneSkipLast.rawValue
            default: info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            }
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: bitsPerPixel,
            bytesPerRow: width * bitsPerPixel / 8, space: space, bitmapInfo: CGBitmapInfo(rawValue: info),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }
}

private struct BurnCase {
    var seed: UInt64
    var sources: [BurnSource]
    var doc: ShotDocument
    var maxPixel: Int?
    var malformed: Bool

    /// The same edit with every box taken away.
    var plain: ShotDocument {
        var images = doc.images
        for index in images.indices { images[index].redactions = [] }
        return ShotDocument(images: images, backdrop: doc.backdrop, arrangement: doc.arrangement)
    }

    var summary: String {
        var parts: [String] = []
        for (index, image) in doc.images.enumerated() {
            let source = sources[index]
            let boxes = image.redactions.map { boxText($0) }.joined(separator: "; ")
            parts.append(
                "img\(index) \(source.width)x\(source.height) \(source.format.rawValue) quarters=\(image.quarters)"
                    + " crop=\(rectText(image.crop)) offset=(\(fmt(image.offset.x)),\(fmt(image.offset.y)))"
                    + " boxes=[\(boxes)]")
        }
        if let backdrop = doc.backdrop {
            parts.append(
                "backdrop padding=\(fmt(backdrop.padding)) inset=\(fmt(backdrop.inset))"
                    + " aspect=\(backdrop.aspect.rawValue) offset=(\(fmt(backdrop.offsetX)),\(fmt(backdrop.offsetY)))")
        } else {
            parts.append("no backdrop")
        }
        let arrangement = doc.arrangement
        parts.append(
            "arrangement=\(arrangement.style.rawValue) gap=\(fmt(arrangement.gap)) align=\(arrangement.align.rawValue)"
                + " matchSizes=\(arrangement.matchSizes)")
        parts.append("maxPixel=\(maxPixel.map { String($0) } ?? "nil")" + (malformed ? " malformed" : ""))
        return parts.joined(separator: " | ")
    }
}

private enum Generator {
    static func makeCase(_ rng: inout BurnRandom, seed: UInt64) -> BurnCase {
        let malformed = rng.chance(0.15)
        let count = rng.pick([1, 1, 2, 3])
        var sources: [BurnSource] = []
        var images: [ShotImage] = []
        for _ in 0..<count {
            let format = rng.pick([PixelFormat.rgba, .rgba, .rgba, .rgba, .rgba, .rgba, .rgba, .bgra, .rgbx, .gray])
            let width = rng.int(40, 240)
            let height = rng.int(40, 240)
            let source = BurnSource.noise(width: width, height: height, format: format, &rng)
            var image = ShotImage(source: SourceImage(source.cgImage()))
            image.quarters = malformed && rng.chance(0.4) ? rng.pick([-3, -1, 4, 5, 7, 10]) : rng.int(0, 3)
            let size = Oracle.turnedSize(width: width, height: height, quarters: image.quarters)
            image.crop = makeCrop(&rng, width: size.width, height: size.height, malformed: malformed)
            let crop = Oracle.crop(image)
            for _ in 0..<rng.int(0, 3) {
                image.redactions.append(
                    makeRedaction(&rng, width: size.width, height: size.height, crop: crop, malformed: malformed))
            }
            if count > 1, rng.chance(0.25) {
                let x = rng.double(-0.3, 0.3)
                let y = rng.double(-0.3, 0.3)
                image.offset = ImageOffset(x: x, y: y)
            }
            sources.append(source)
            images.append(image)
        }
        if images.allSatisfy({ $0.redactions.isEmpty }) {
            let crop = Oracle.crop(images[0])
            let rect = PixelRect(
                x: crop.x0 + crop.width / 4, y: crop.y0 + crop.height / 4, width: max(1, crop.width / 2),
                height: max(1, crop.height / 2))
            images[0].redactions.append(Redaction(rect: rect, style: rng.pick(RedactStyle.allCases)))
        }

        var backdrop: Backdrop?
        if rng.chance(count == 1 ? 0.5 : 0.7) {
            let padding = rng.unit()
            let inset = rng.chance(0.5) ? rng.unit() : 0
            let aspect = rng.pick([Aspect.auto, .auto, .square, .portrait4x5, .story9x16, .wide16x9])
            let offsetX = rng.chance(0.5) ? rng.double(-1, 1) : 0
            let offsetY = rng.chance(0.5) ? rng.double(-1, 1) : 0
            let swapped = rng.chance(0.5)
            let angle = rng.double(0, 360)
            let solid = rng.chance(0.3)
            let fill: Fill =
                solid
                ? .solid(RGBA(0.2, 0.45, 0.35))
                : .gradient(presetID: "ocean", style: .linear, swapped: swapped, angle: angle)
            backdrop = Backdrop(
                padding: padding, shadow: 0, inset: inset, outerRadius: 0, innerRadius: 0, aspect: aspect,
                offsetX: offsetX, offsetY: offsetY, fill: fill)
        }
        let style = rng.pick([Arrangement.Style.row, .column, .grid, .cascade])
        let gap = rng.unit()
        let align = rng.pick([Arrangement.Align.start, .center, .end])
        let matchSizes = rng.chance(0.6)
        let doc = ShotDocument(
            images: images, backdrop: backdrop,
            arrangement: Arrangement(style: style, gap: gap, align: align, matchSizes: matchSizes))
        var maxPixel: Int?
        if malformed, rng.chance(0.3) {
            maxPixel = rng.pick([0, 1, 2, 7, -3])
        } else if rng.chance(0.2) {
            let size = Layout.composition(for: doc).size
            let share = rng.double(0.4, 0.95)
            maxPixel = max(8, Int(Double(max(size.width, size.height)) * share))
        }
        return BurnCase(seed: seed, sources: sources, doc: doc, maxPixel: maxPixel, malformed: malformed)
    }

    /// A crop in the turned frame: the whole picture, a part of it, or (malformed) empty, outside, larger or
    /// overhanging.
    static func makeCrop(_ rng: inout BurnRandom, width: Int, height: Int, malformed: Bool) -> PixelRect {
        if malformed, rng.chance(0.5) {
            switch rng.int(0, 3) {
            case 0: return PixelRect(x: 0, y: 0, width: 0, height: height)
            case 1: return PixelRect(x: width + 5, y: 0, width: 20, height: 20)
            case 2: return PixelRect(x: -10, y: -10, width: width + 20, height: height + 20)
            default: return PixelRect(x: width / 2, y: height / 2, width: width, height: height)
            }
        }
        if rng.chance(0.35) { return PixelRect(x: 0, y: 0, width: width, height: height) }
        let x = rng.int(0, width / 3)
        let y = rng.int(0, height / 3)
        let cropWidth = rng.int(max(8, width / 3), width - x)
        let cropHeight = rng.int(max(8, height / 3), height - y)
        return PixelRect(x: x, y: y, width: cropWidth, height: cropHeight)
    }

    static func makeRedaction(
        _ rng: inout BurnRandom, width: Int, height: Int, crop: IntBox, malformed: Bool
    ) -> Redaction {
        let style = rng.pick(RedactStyle.allCases)
        let soft = rng.unit()
        let strength = rng.pick([0, 1, soft])
        let custom = RedactTint.custom(rgb: UInt32(truncatingIfNeeded: rng.next()) & 0xFF_FFFF)
        let tint = rng.chance(0.2) ? custom : rng.pick(RedactTint.presets)
        if rng.chance(0.4) {
            let words = makeWords(&rng, width: width, height: height, crop: crop)
            if let rect = textRect(words, width: width, height: height) {
                return Redaction(
                    rect: rect, style: style, target: .text(boxes: words), tint: tint, strength: strength, drawn: rect)
            }
        }
        var boxWidth = rng.int(1, max(2, width * 2 / 3))
        var boxHeight = rng.int(1, max(2, height * 2 / 3))
        let x = place(&rng, length: boxWidth, span: width, low: crop.x0, high: crop.x1)
        let y = place(&rng, length: boxHeight, span: height, low: crop.y0, high: crop.y1)
        if malformed, rng.chance(0.3) {
            if rng.chance(0.5) { boxWidth = rng.pick([0, -5, -40]) } else { boxHeight = rng.pick([0, -5, -40]) }
        }
        return Redaction(
            rect: PixelRect(x: x, y: y, width: boxWidth, height: boxHeight), style: style, tint: tint,
            strength: strength)
    }

    /// Where a box of `length` starts along a side of `span`: anywhere (partly outside too), on either edge of the
    /// picture, across either edge of the crop (`low`..<`high`), or inside the crop.
    static func place(_ rng: inout BurnRandom, length: Int, span: Int, low: Int, high: Int) -> Int {
        switch rng.int(0, 6) {
        case 0: return rng.int(-length / 2, span - length / 2)
        case 1: return 0
        case 2: return span - length
        case 3: return low - length / 2
        case 4: return high - length / 2
        default: return low + rng.int(0, max(0, high - low - length))
        }
    }

    /// One or two lines of one to three words, as OCR would find them: inside the picture, one height per line. Lines
    /// sit at least a pixel apart once padded, and words on a line either join into one bar or sit a bar's height
    /// apart.
    static func makeWords(_ rng: inout BurnRandom, width: Int, height: Int, crop: IntBox) -> [PixelRect] {
        let lines = rng.int(1, 2)
        let wordHeight = rng.int(4, 16)
        let pad = max(2, wordHeight / 4)
        let startX = rng.chance(0.6) ? crop.x0 + rng.int(0, max(0, crop.width - 20)) : rng.int(-10, width - 4)
        var y = rng.chance(0.6) ? crop.y0 + rng.int(0, max(0, crop.height - 20)) : rng.int(-10, height - 4)
        var words: [PixelRect] = []
        for _ in 0..<lines {
            var x = startX
            for _ in 0..<rng.int(1, 3) {
                let wordWidth = rng.int(4, 40)
                words.append(PixelRect(x: x, y: y, width: wordWidth, height: wordHeight))
                x += wordWidth + rng.int(1, 2 * wordHeight + 6)
            }
            y += wordHeight + 2 * pad + rng.int(1, 12)
        }
        return words.compactMap { word in
            let x0 = max(word.x, 0)
            let y0 = max(word.y, 0)
            let x1 = min(word.x + word.width, width)
            let y1 = min(word.y + word.height, height)
            guard x1 - x0 >= 2, y1 - y0 >= 2 else { return nil }
            return PixelRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
        }
    }

    /// A Text box's rect as the editor makes it: its padded words together, inside the picture.
    static func textRect(_ words: [PixelRect], width: Int, height: Int) -> PixelRect? {
        guard let first = words.first else { return nil }
        let joined = words.dropFirst().reduce(Oracle.padded(first)) { $0.union(Oracle.padded($1)) }
        guard let inside = joined.intersection(IntBox(x0: 0, y0: 0, x1: width, y1: height)) else { return nil }
        return PixelRect(x: inside.x0, y: inside.y0, width: inside.width, height: inside.height)
    }
}

private enum Anchors {
    struct Shot {
        var width: Int
        var height: Int
        var quarters = 0
        var crop: PixelRect?
        var redactions: [Redaction]
    }

    static func all() -> [(String, BurnCase)] {
        [
            ("turnedCrop", turnedCrop()), ("eraseWholeCrop", eraseWholeCrop()), ("cascade", cascade()),
            ("scaledRow", scaledRow()),
        ]
    }

    /// One turned, cropped screenshot with no backdrop: the crop's offset decides where every box lands.
    static func turnedCrop() -> BurnCase {
        make(
            0xA1,
            [
                Shot(
                    width: 160, height: 120, quarters: 1, crop: PixelRect(x: 20, y: 30, width: 80, height: 100),
                    redactions: [
                        Redaction(rect: PixelRect(x: 30, y: 50, width: 40, height: 30), style: .solid, tint: .coral),
                        Redaction(rect: PixelRect(x: 40, y: 100, width: 40, height: 24), style: .blur, strength: 0),
                    ])
            ], backdrop: nil)
    }

    /// An erase box over the whole crop leaves the eraser no ring of pixels around it to fill from.
    static func eraseWholeCrop() -> BurnCase {
        make(
            0xA2,
            [
                Shot(
                    width: 100, height: 80, crop: PixelRect(x: 10, y: 10, width: 40, height: 30),
                    redactions: [Redaction(rect: PixelRect(x: 0, y: 0, width: 100, height: 80), style: .erase)])
            ], backdrop: nil)
    }

    /// Three turned and cropped screenshots, tilted and overlapping, on a backdrop with an inset.
    static func cascade() -> BurnCase {
        let first = [PixelRect(x: 20, y: 40, width: 30, height: 10), PixelRect(x: 55, y: 40, width: 25, height: 10)]
        let third = [PixelRect(x: 30, y: 20, width: 40, height: 12), PixelRect(x: 30, y: 50, width: 50, height: 12)]
        return make(
            0xA3,
            [
                Shot(
                    width: 120, height: 200, crop: PixelRect(x: 10, y: 20, width: 100, height: 150),
                    redactions: [text(first, .solid, width: 120, height: 200, tint: .ink)]),
                Shot(
                    width: 200, height: 120, quarters: 1,
                    redactions: [
                        Redaction(
                            rect: PixelRect(x: 10, y: 10, width: 60, height: 60), style: .pixelate, strength: 0.5),
                        Redaction(rect: PixelRect(x: 20, y: 120, width: 70, height: 40), style: .erase),
                    ]),
                Shot(
                    width: 90, height: 160, quarters: 3, crop: PixelRect(x: 5, y: 5, width: 140, height: 80),
                    redactions: [text(third, .blur, width: 160, height: 90)]),
            ],
            backdrop: Backdrop(padding: 0.5, shadow: 0, inset: 0.4, outerRadius: 0, innerRadius: 0),
            arrangement: Arrangement(style: .cascade))
    }

    /// Two screenshots of different sizes matched in a row on a square backdrop, exported at a smaller size.
    static func scaledRow() -> BurnCase {
        let words = [PixelRect(x: 40, y: 30, width: 50, height: 14), PixelRect(x: 100, y: 30, width: 30, height: 14)]
        return make(
            0xA4,
            [
                Shot(
                    width: 80, height: 60,
                    redactions: [
                        Redaction(rect: PixelRect(x: 10, y: 10, width: 30, height: 20), style: .solid, tint: .blue)
                    ]),
                Shot(
                    width: 200, height: 150, quarters: 2, crop: PixelRect(x: 20, y: 10, width: 160, height: 120),
                    redactions: [text(words, .erase, width: 200, height: 150, tint: .coral)]),
            ],
            backdrop: Backdrop(padding: 0.3, shadow: 0, inset: 0, outerRadius: 0, innerRadius: 0, aspect: .square),
            arrangement: Arrangement(style: .row, matchSizes: true), maxPixel: 300)
    }

    static func text(
        _ words: [PixelRect], _ style: RedactStyle, width: Int, height: Int, tint: RedactTint = .gray
    ) -> Redaction {
        let rect = Generator.textRect(words, width: width, height: height)!
        return Redaction(rect: rect, style: style, target: .text(boxes: words), tint: tint, drawn: rect)
    }

    static func make(
        _ seed: UInt64, _ shots: [Shot], backdrop: Backdrop?, arrangement: Arrangement = Arrangement(),
        maxPixel: Int? = nil
    ) -> BurnCase {
        var rng = BurnRandom(seed: seed)
        var sources: [BurnSource] = []
        var images: [ShotImage] = []
        for shot in shots {
            let source = BurnSource.noise(width: shot.width, height: shot.height, format: .rgba, &rng)
            var image = ShotImage(source: SourceImage(source.cgImage()))
            image.quarters = shot.quarters
            let size = Oracle.turnedSize(width: shot.width, height: shot.height, quarters: shot.quarters)
            image.crop = shot.crop ?? PixelRect(x: 0, y: 0, width: size.width, height: size.height)
            image.redactions = shot.redactions
            sources.append(source)
            images.append(image)
        }
        return BurnCase(
            seed: seed, sources: sources,
            doc: ShotDocument(images: images, backdrop: backdrop, arrangement: arrangement), maxPixel: maxPixel,
            malformed: false)
    }
}

// MARK: - Oracle

/// A pixel box, half open: x0..<x1, y0..<y1.
private struct IntBox: Equatable {
    var x0: Int
    var y0: Int
    var x1: Int
    var y1: Int

    init(x0: Int, y0: Int, x1: Int, y1: Int) {
        self.x0 = x0
        self.y0 = y0
        self.x1 = x1
        self.y1 = y1
    }

    init(_ rect: PixelRect) {
        self.init(x0: rect.x, y0: rect.y, x1: rect.x + rect.width, y1: rect.y + rect.height)
    }

    var width: Int { x1 - x0 }
    var height: Int { y1 - y0 }
    var isEmpty: Bool { x1 <= x0 || y1 <= y0 }

    func intersection(_ other: IntBox) -> IntBox? {
        let box = IntBox(
            x0: max(x0, other.x0), y0: max(y0, other.y0), x1: min(x1, other.x1), y1: min(y1, other.y1))
        return box.isEmpty ? nil : box
    }

    func union(_ other: IntBox) -> IntBox {
        IntBox(x0: min(x0, other.x0), y0: min(y0, other.y0), x1: max(x1, other.x1), y1: max(y1, other.y1))
    }

    func grown(_ margin: Int) -> IntBox {
        IntBox(x0: x0 - margin, y0: y0 - margin, x1: x1 + margin, y1: y1 + margin)
    }

    func inset(_ margin: Double) -> Span {
        Span(
            x0: Double(x0) + margin, y0: Double(y0) + margin, x1: Double(x1) - margin, y1: Double(y1) - margin)
    }

    func containsPixel(_ x: Int, _ y: Int) -> Bool { x >= x0 && x < x1 && y >= y0 && y < y1 }

    func holds(_ x: Double, _ y: Double) -> Bool {
        x >= Double(x0) && x < Double(x1) && y >= Double(y0) && y < Double(y1)
    }
}

/// A box in continuous pixels of the turned picture.
private struct Span {
    var x0: Double
    var y0: Double
    var x1: Double
    var y1: Double

    var isEmpty: Bool { x1 <= x0 || y1 <= y0 }

    func contains(_ x: Double, _ y: Double) -> Bool { x >= x0 && x < x1 && y >= y0 && y < y1 }
}

/// What the document says, worked out here and not asked of the renderer.
private enum Oracle {
    static func normalized(_ quarters: Int) -> Int { ((quarters % 4) + 4) % 4 }

    static func turnedSize(width: Int, height: Int, quarters: Int) -> (width: Int, height: Int) {
        normalized(quarters) % 2 == 0 ? (width, height) : (height, width)
    }

    /// The crop that shows: the crop clamped to the turned picture, or the whole picture when nothing is left.
    static func crop(_ image: ShotImage) -> IntBox {
        let source = image.source.pixelSize
        let size = turnedSize(width: source.width, height: source.height, quarters: image.quarters)
        let full = IntBox(x0: 0, y0: 0, x1: size.width, y1: size.height)
        return IntBox(image.crop).intersection(full) ?? full
    }

    /// A word with a quarter of its height around it, never under 2 pixels: ascenders, descenders and anti-aliasing.
    static func padded(_ word: PixelRect) -> IntBox {
        let pad = max(2, word.height / 4)
        return IntBox(
            x0: word.x - pad, y0: word.y - pad, x1: word.x + word.width + pad, y1: word.y + word.height + pad)
    }

    /// What a box must hide: its area, or each padded word.
    static func hidden(_ redaction: Redaction) -> [IntBox] {
        switch redaction.target {
        case .area: return [IntBox(redaction.rect)]
        case .text(let words): return words.map { padded($0) }
        }
    }

    /// The secret itself: the area, or the words as OCR found them.
    static func secret(_ redaction: Redaction) -> [IntBox] {
        switch redaction.target {
        case .area: return [IntBox(redaction.rect)]
        case .text(let words): return words.map { IntBox($0) }
        }
    }

    /// Every pixel a box can write.
    static func reach(_ redaction: Redaction) -> IntBox? {
        let boxes = hidden(redaction).filter { !$0.isEmpty }
        guard let first = boxes.first else { return nil }
        return boxes.dropFirst().reduce(first) { $0.union($1) }
    }

    /// Where pixel (x, y) of a `width` x `height` source lands after `quarters` clockwise turns. One turn takes it to
    /// (height - 1 - y, x) in a picture `height` wide.
    static func turned(_ x: Int, _ y: Int, width: Int, height: Int, quarters: Int) -> (x: Int, y: Int) {
        var (px, py, w, h) = (x, y, width, height)
        for _ in 0..<normalized(quarters) {
            (px, py, w, h) = (h - 1 - py, px, h, w)
        }
        return (px, py)
    }

    /// `source` with other noise in every pixel that lands under `secret` (boxes of the turned picture). Nil when no
    /// changed pixel lands inside `crop`, where it could show.
    static func changed(
        _ source: BurnSource, under secret: [IntBox], quarters: Int, visibleIn crop: IntBox, _ rng: inout BurnRandom
    ) -> BurnSource? {
        var result = source
        var visible = false
        for y in 0..<source.height {
            for x in 0..<source.width {
                let point = turned(x, y, width: source.width, height: source.height, quarters: quarters)
                guard secret.contains(where: { $0.containsPixel(point.x, point.y) }) else { continue }
                let at = (y * source.width + x) * 3
                for channel in 0..<3 {
                    result.rgb[at + channel] ^= UInt8(truncatingIfNeeded: 1 + rng.int(0, 254))
                }
                if crop.containsPixel(point.x, point.y) { visible = true }
            }
        }
        return visible ? result : nil
    }
}

/// Where one screenshot's turned picture lands in the output, from its card's place and the oracle's crop.
private struct CardMap {
    let crop: IntBox
    let imageRect: CGRect
    let cardRect: CGRect
    /// Clockwise on screen, about the card's center.
    let rotation: Double
    /// Output pixels per canvas pixel.
    let sx: Double
    let sy: Double

    var scaleX: Double { Double(imageRect.width) / Double(crop.width) }
    var scaleY: Double { Double(imageRect.height) / Double(crop.height) }
    /// Output pixels per pixel of the turned picture, along the tighter axis.
    var outputScale: Double { min(scaleX * sx, scaleY * sy) }

    /// A canvas point turned by `angle` (clockwise on screen, where y runs down) about the card's center.
    private func turn(_ x: Double, _ y: Double, by angle: Double) -> (x: Double, y: Double) {
        guard angle != 0 else { return (x, y) }
        let cx = Double(cardRect.midX)
        let cy = Double(cardRect.midY)
        let dx = x - cx
        let dy = y - cy
        return (cx + dx * cos(angle) - dy * sin(angle), cy + dx * sin(angle) + dy * cos(angle))
    }

    /// The point of the turned picture that the center of output pixel (ox, oy) shows.
    func picturePoint(ox: Int, oy: Int) -> (x: Double, y: Double) {
        let flat = turn((Double(ox) + 0.5) / sx, (Double(oy) + 0.5) / sy, by: -rotation)
        return (
            Double(crop.x0) + (flat.x - Double(imageRect.minX)) / scaleX,
            Double(crop.y0) + (flat.y - Double(imageRect.minY)) / scaleY
        )
    }

    /// Where a point of the turned picture lands in the output.
    func outputPoint(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
        let canvas = turn(
            Double(imageRect.minX) + (x - Double(crop.x0)) * scaleX,
            Double(imageRect.minY) + (y - Double(crop.y0)) * scaleY, by: rotation)
        return (canvas.x * sx, canvas.y * sy)
    }

    /// Whether this card as drawn covers output pixel (ox, oy), or comes within `margin` canvas pixels of it.
    func covers(ox: Int, oy: Int, margin: Double) -> Bool {
        let flat = turn((Double(ox) + 0.5) / sx, (Double(oy) + 0.5) / sy, by: -rotation)
        return flat.x >= Double(cardRect.minX) - margin && flat.x < Double(cardRect.maxX) + margin
            && flat.y >= Double(cardRect.minY) - margin && flat.y < Double(cardRect.maxY) + margin
    }
}

// MARK: - Checks

private enum Checker {
    /// Boxes closer than this to another box of the same screenshot are left out of P2: an erase reads a ring 3
    /// pixels wide around its box, and a blur next to it may have smeared the other box's pixels into that ring.
    static let isolation = 8

    static func check(_ made: BurnCase, tag: String, replay: String, into report: inout BurnReport) {
        report.cases += 1
        if made.malformed { report.malformed += 1 }
        var lines: [String] = []
        defer {
            for line in lines { report.fail("PBT-FAIL \(tag) \(line)\n  replay: \(replay)\n  case: \(made.summary)") }
        }

        // P3: a render either throws one of the renderer's own errors or returns a picture the other checks hold for.
        let output: CGImage
        do {
            output = try Renderer.render(made.doc, maxPixel: made.maxPixel)
            report.renders += 1
        } catch {
            report.thrown += 1
            if !(error is RedactorError || error is RasterError) {
                lines.append("prop=P3 threw \(error), which is neither a RedactorError nor a RasterError")
            } else if !made.malformed {
                lines.append("prop=THROW a well-formed edit threw \(error)")
            }
            return
        }
        let plain: CGImage
        do {
            plain = try Renderer.render(made.plain, maxPixel: made.maxPixel)
            report.renders += 1
        } catch {
            lines.append("prop=THROW the same edit with no boxes threw \(error)")
            return
        }
        guard plain.width == output.width, plain.height == output.height else {
            lines.append(
                "prop=P1 the edit renders \(output.width)x\(output.height),"
                    + " with no boxes \(plain.width)x\(plain.height)")
            return
        }
        let out = rgbaBytes(output)
        let bare = rgbaBytes(plain)
        let composition = Layout.composition(for: made.doc)
        let sx = Double(output.width) / Double(composition.size.width)
        let sy = Double(output.height) / Double(composition.size.height)
        let maps = zip(made.doc.images, composition.placements).map { image, placement in
            CardMap(
                crop: Oracle.crop(image), imageRect: placement.imageRect, cardRect: placement.cardRect,
                rotation: placement.rotation, sx: sx, sy: sy)
        }
        lines += coverage(made, maps: maps, out: out, bare: bare, width: output.width, height: output.height, &report)
        lines += nonInterference(made, maps: maps, out: out, width: output.width, &report)
    }

    /// P1: inside each box's visible part, mapped to the output, the pixels differ from the render with no boxes, and a
    /// solid box shows its tint.
    static func coverage(
        _ made: BurnCase, maps: [CardMap], out: [UInt8], bare: [UInt8], width: Int, height: Int,
        _ report: inout BurnReport
    ) -> [String] {
        var lines: [String] = []
        let exact =
            made.doc.images.count == 1 && made.doc.backdrop == nil && width == maps[0].crop.width
            && height == maps[0].crop.height
        let tolerance = exact ? 0 : 2
        for (i, image) in made.doc.images.enumerated() {
            let map = maps[i]
            let later = maps[(i + 1)...]
            let scale = map.outputScale
            guard scale > 0, scale.isFinite else { continue }
            let band = 2.5 / scale
            let fillBand = exact ? band : band + 4 / scale + 4
            let laterMargin = 3 / min(map.sx, map.sy)
            for (j, redaction) in image.redactions.enumerated() {
                let laterBoxes = image.redactions[(j + 1)...].compactMap { Oracle.reach($0)?.grown(2) }
                let rgb = redaction.tint.rgb
                let want = [Int((rgb >> 16) & 0xFF), Int((rgb >> 8) & 0xFF), Int(rgb & 0xFF), 255]
                var checked = 0
                var same = 0
                var filled = 0
                var off = 0
                var firstSame = ""
                var firstOff = ""
                for region in Oracle.hidden(redaction) {
                    guard let visible = region.intersection(map.crop) else { continue }
                    let inner = visible.inset(band)
                    guard !inner.isEmpty else { continue }
                    let fillInner = visible.inset(fillBand)
                    let corners = [
                        map.outputPoint(inner.x0, inner.y0), map.outputPoint(inner.x1, inner.y0),
                        map.outputPoint(inner.x0, inner.y1), map.outputPoint(inner.x1, inner.y1),
                    ]
                    let xs = corners.map { $0.x }
                    let ys = corners.map { $0.y }
                    let minX = max(0, Int((xs.min() ?? 0).rounded(.down)) - 1)
                    let maxX = min(width - 1, Int((xs.max() ?? 0).rounded(.up)) + 1)
                    let minY = max(0, Int((ys.min() ?? 0).rounded(.down)) - 1)
                    let maxY = min(height - 1, Int((ys.max() ?? 0).rounded(.up)) + 1)
                    guard minX <= maxX, minY <= maxY else { continue }
                    for oy in minY...maxY {
                        for ox in minX...maxX {
                            let point = map.picturePoint(ox: ox, oy: oy)
                            guard inner.contains(point.x, point.y) else { continue }
                            guard !later.contains(where: { $0.covers(ox: ox, oy: oy, margin: laterMargin) }) else {
                                continue
                            }
                            let at = (oy * width + ox) * 4
                            checked += 1
                            if out[at] == bare[at], out[at + 1] == bare[at + 1], out[at + 2] == bare[at + 2],
                                out[at + 3] == bare[at + 3]
                            {
                                same += 1
                                if firstSame.isEmpty { firstSame = "(\(ox),\(oy))" }
                            }
                            guard redaction.style == .solid, fillInner.contains(point.x, point.y),
                                !laterBoxes.contains(where: { $0.holds(point.x, point.y) })
                            else { continue }
                            filled += 1
                            let got = (0..<4).map { Int(out[at + $0]) }
                            if zip(got, want).contains(where: { abs($0 - $1) > tolerance }) {
                                off += 1
                                if firstOff.isEmpty { firstOff = "(\(ox),\(oy)) is \(got)" }
                            }
                        }
                    }
                }
                guard checked > 0 else { continue }
                report.coverageBoxes[redaction.style, default: 0] += 1
                if case .text = redaction.target { report.coverageTextBoxes += 1 }
                report.coveragePixels += checked
                if same > checked / 50 + 1 {
                    lines.append(
                        "prop=P1 img=\(i) box=\(j) \(boxText(redaction)): \(same) of \(checked) output pixels inside"
                            + " the box equal the render with no boxes, first at output \(firstSame)")
                }
                if off > 0 {
                    lines.append(
                        "prop=P1 img=\(i) box=\(j) \(boxText(redaction)): \(off) of \(filled) solid pixels are not"
                            + " its tint \(want) within \(tolerance), first at output \(firstOff)")
                }
            }
        }
        return lines
    }

    /// P2: new pixels under one solid or erase box, clear of the other boxes, change no byte of the output.
    static func nonInterference(
        _ made: BurnCase, maps: [CardMap], out: [UInt8], width: Int, _ report: inout BurnReport
    ) -> [String] {
        var lines: [String] = []
        for (i, image) in made.doc.images.enumerated() {
            for (j, redaction) in image.redactions.enumerated()
            where redaction.style == .solid || redaction.style == .erase {
                guard let reach = Oracle.reach(redaction) else { continue }
                let near = reach.grown(isolation)
                let crowded = image.redactions.indices.contains { other in
                    other != j && Oracle.reach(image.redactions[other]).flatMap { $0.intersection(near) } != nil
                }
                guard !crowded else { continue }
                var rng = BurnRandom(seed: made.seed ^ 0xA5A5_5A5A_0F0F_F0F0 ^ UInt64(i * 256 + j))
                guard
                    let changed = Oracle.changed(
                        made.sources[i], under: Oracle.secret(redaction), quarters: image.quarters,
                        visibleIn: maps[i].crop, &rng)
                else { continue }
                var images = made.doc.images
                images[i] = ShotImage(source: SourceImage(changed.cgImage()), state: image.state)
                let other = ShotDocument(images: images, backdrop: made.doc.backdrop, arrangement: made.doc.arrangement)
                let second: [UInt8]
                do {
                    second = try rgbaBytes(Renderer.render(other, maxPixel: made.maxPixel))
                    report.renders += 1
                } catch {
                    lines.append("prop=P3 img=\(i) box=\(j): new pixels under the box made the render throw \(error)")
                    continue
                }
                report.isolatedBoxes[redaction.style, default: 0] += 1
                if Oracle.normalized(image.quarters) != 0 { report.isolatedTurned += 1 }
                guard second != out else { continue }
                guard second.count == out.count else {
                    lines.append("prop=P2 img=\(i) box=\(j): new pixels under the box changed the output's size")
                    continue
                }
                var differing = 0
                var first = ""
                for pixel in 0..<(out.count / 4) {
                    let at = pixel * 4
                    guard
                        out[at] != second[at] || out[at + 1] != second[at + 1] || out[at + 2] != second[at + 2]
                            || out[at + 3] != second[at + 3]
                    else { continue }
                    differing += 1
                    if first.isEmpty { first = "(\(pixel % width),\(pixel / width))" }
                }
                lines.append(
                    "prop=P2 img=\(i) box=\(j) \(boxText(redaction)): new pixels under the box changed \(differing)"
                        + " output pixels, first at output \(first)")
            }
        }
        return lines
    }
}

private struct BurnReport {
    static let shownFailures = 6

    let run: String
    let start = Date()
    var failures = 0
    var cases = 0
    var malformed = 0
    var thrown = 0
    var renders = 0
    var coverageBoxes: [RedactStyle: Int] = [:]
    var coverageTextBoxes = 0
    var coveragePixels = 0
    var isolatedBoxes: [RedactStyle: Int] = [:]
    var isolatedTurned = 0

    init(run: String) { self.run = run }

    mutating func fail(_ message: String) {
        failures += 1
        guard failures <= Self.shownFailures else { return }
        print(message)
        Issue.record(Comment(rawValue: message))
    }

    func finish(requireReach: Bool) {
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        let p1 = RedactStyle.allCases.map { "\($0.rawValue)=\(coverageBoxes[$0, default: 0])" }.joined(separator: " ")
        let p2 = [RedactStyle.solid, .erase].map { "\($0.rawValue)=\(isolatedBoxes[$0, default: 0])" }
            .joined(separator: " ")
        print(
            "PBT \(run): \(cases) cases (\(malformed) malformed, \(thrown) threw), \(renders) renders, \(ms) ms;"
                + " P1 boxes \(p1) text=\(coverageTextBoxes) pixels=\(coveragePixels); P2 boxes \(p2)"
                + " turned=\(isolatedTurned); failures=\(failures)")
        if failures > Self.shownFailures {
            Issue.record(Comment(rawValue: "PBT-FAIL \(run): \(failures - Self.shownFailures) more failures not shown"))
        }
        guard requireReach else { return }
        for style in RedactStyle.allCases {
            #expect(
                coverageBoxes[style, default: 0] > 0,
                "PBT-FAIL \(run): no \(style.rawValue) box reached P1, so the generator lost its reach")
        }
        #expect(coverageTextBoxes > 0, "PBT-FAIL \(run): no Text box reached P1")
        #expect(isolatedBoxes[.solid, default: 0] > 0, "PBT-FAIL \(run): no solid box reached P2")
        #expect(isolatedBoxes[.erase, default: 0] > 0, "PBT-FAIL \(run): no erase box reached P2")
    }
}

// MARK: - Helpers

/// Premultiplied RGBA bytes in sRGB, row 0 at the top.
private func rgbaBytes(_ image: CGImage) -> [UInt8] {
    var buffer = [UInt8](repeating: 0, count: image.width * image.height * 4)
    buffer.withUnsafeMutableBytes { raw in
        guard
            let ctx = CGContext(
                data: raw.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return }
        ctx.setBlendMode(.copy)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }
    return buffer
}

private func hex(_ value: UInt64) -> String { "0x" + String(value, radix: 16) }

private func fmt(_ value: Double) -> String { String(format: "%.2f", value) }

private func rectText(_ rect: PixelRect) -> String { "(\(rect.x),\(rect.y),\(rect.width),\(rect.height))" }

private func boxText(_ redaction: Redaction) -> String {
    let target: String
    switch redaction.target {
    case .area: target = "area"
    case .text(let words): target = "text words=[" + words.map(rectText).joined(separator: ",") + "]"
    }
    return "\(redaction.style.rawValue) \(target) rect=\(rectText(redaction.rect)) strength=\(fmt(redaction.strength))"
        + " tint=\(redaction.tint.storage)"
}
