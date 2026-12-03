import CoreGraphics
import Foundation

/// The decoded screenshot. A class so undo snapshots share one image instead of copying pixels.
final class SourceImage: Sendable {
    let cgImage: CGImage
    init(_ cgImage: CGImage) { self.cgImage = cgImage }
    var pixelSize: PixelSize { PixelSize(width: cgImage.width, height: cgImage.height) }
}

extension SourceImage: Equatable {
    static func == (lhs: SourceImage, rhs: SourceImage) -> Bool { lhs === rhs }
}

struct PixelSize: Codable, Equatable, Hashable, Sendable {
    var width: Int
    var height: Int
    init(width: Int, height: Int) { self.width = width; self.height = height }
}

/// A rectangle in source-image pixels, origin top-left.
struct PixelRect: Codable, Equatable, Hashable, Sendable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
    init(_ size: PixelSize) { self.init(x: 0, y: 0, width: size.width, height: size.height) }
    var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

struct RGBA: Codable, Equatable, Hashable, Sendable {
    var r: Double, g: Double, b: Double, a: Double
    init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }
}

enum Aspect: String, Codable, CaseIterable, Sendable {
    case auto, square, portrait4x5, story9x16, wide16x9
}

enum GradientStyle: String, Codable, CaseIterable, Sendable { case linear, mesh }

enum Fill: Codable, Equatable, Hashable, Sendable {
    case solid(RGBA)
    /// presetID indexes BackdropPresets.gradients. angle in degrees.
    case gradient(presetID: String, style: GradientStyle, swapped: Bool, angle: Double)
    /// wallpaperID names an asset in Wallpapers/. blur 0...1.
    case wallpaper(wallpaperID: String, blur: Double)
    /// photoID names a photo in PhotoBackdropStore. The document holds the id, never the pixels. blur 0...1.
    case photo(photoID: String, blur: Double)
}

extension Fill {
    /// The blur of an image backdrop, a wallpaper or a photo. Nil for solid and gradient fills.
    var imageBlur: Double? {
        switch self {
        case .wallpaper(_, let blur), .photo(_, let blur): blur
        case .solid, .gradient: nil
        }
    }

    func settingImageBlur(_ blur: Double) -> Fill {
        switch self {
        case .wallpaper(let wallpaperID, _): .wallpaper(wallpaperID: wallpaperID, blur: blur)
        case .photo(let photoID, _): .photo(photoID: photoID, blur: blur)
        case .solid, .gradient: self
        }
    }
}

/// Every slider is 0...1 so the UI binds them uniformly; the renderer maps them to pixels.
struct Backdrop: Codable, Equatable, Hashable, Sendable {
    var padding: Double
    var shadow: Double
    var inset: Double
    var outerRadius: Double
    var innerRadius: Double
    var aspect: Aspect
    /// Drag-to-move, as a fraction of the free space on each axis (-1...1). Recenter sets .zero.
    var offsetX: Double
    var offsetY: Double
    var fill: Fill

    init(
        padding: Double = 0.5, shadow: Double = 0.3, inset: Double = 0, outerRadius: Double = 0,
        innerRadius: Double = 0.5, aspect: Aspect = .auto, offsetX: Double = 0, offsetY: Double = 0,
        fill: Fill = .gradient(presetID: "ocean", style: .linear, swapped: false, angle: 0)
    ) {
        self.padding = padding; self.shadow = shadow; self.inset = inset; self.outerRadius = outerRadius
        self.innerRadius = innerRadius; self.aspect = aspect; self.offsetX = offsetX; self.offsetY = offsetY;
        self.fill = fill
    }
}

/// How a redaction hides what it covers.
enum RedactStyle: String, Codable, CaseIterable, Sendable {
    /// A heavy blur confined to the covered pixels. Strong enough that text inside cannot be read back.
    case blur
    case pixelate
    /// A flat bar in the tint color, the classic black-out. Nothing of the covered pixels is left.
    case solid
    /// Fills from the surrounding edges, so nothing of the covered pixels is left.
    case erase
}

/// What a redaction covers inside its box.
enum RedactTarget: Codable, Equatable, Hashable, Sendable {
    /// The whole box.
    case area
    /// Only the words OCR found in the box when it was made, so rendering never runs Vision.
    case text(boxes: [PixelRect])
}

/// A wash laid over a blur or an erase. Gray leaves an area blur, and an erase, as the ground itself. The five
/// presets are named values. `custom` is any other color, picked from the fuller set of colors.
enum RedactTint: Codable, Equatable, Hashable, Sendable {
    case gray, ink, white, coral, blue
    case custom(rgb: UInt32)

    static let presets: [RedactTint] = [.gray, .ink, .white, .coral, .blue]

    /// sRGB, 0xRRGGBB.
    var rgb: UInt32 {
        switch self {
        case .gray: 0x8E8E93
        case .ink: 0x1C1C1E
        case .white: 0xF2F2F7
        case .coral: 0xFF6B4A
        case .blue: 0x3B82F6
        case .custom(let rgb): rgb & 0xFFFFFF
        }
    }

    /// What an edit and the settings save: a preset's name, the same as before custom colors existed, or "#RRGGBB"
    /// for a custom color.
    var storage: String {
        switch self {
        case .gray: return "gray"
        case .ink: return "ink"
        case .white: return "white"
        case .coral: return "coral"
        case .blue: return "blue"
        case .custom:
            let hex = String(rgb, radix: 16, uppercase: true)
            return "#" + String(repeating: "0", count: 6 - hex.count) + hex
        }
    }

    init?(storage: String) {
        switch storage {
        case "gray": self = .gray
        case "ink": self = .ink
        case "white": self = .white
        case "coral": self = .coral
        case "blue": self = .blue
        default:
            let digits = storage.dropFirst()
            guard storage.hasPrefix("#"), digits.count == 6, digits.allSatisfy(\.isHexDigit),
                let rgb = UInt32(digits, radix: 16)
            else { return nil }
            self = .custom(rgb: rgb)
        }
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let storage = try container.decode(String.self)
        guard let tint = RedactTint(storage: storage) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Unknown redaction tint \(storage)")
        }
        self = tint
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(storage)
    }
}

struct Redaction: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    var rect: PixelRect
    var style: RedactStyle
    var target: RedactTarget
    var tint: RedactTint
    /// How strong the hiding is, 0...1: how far a blur spreads, and how big pixelate's blocks are. 1 is the heavy
    /// default. Solid and erase ignore it.
    var strength: Double
    /// The area the user drew or last shaped, kept for a text box so Area can hide all of it. Nil for a box Shott
    /// placed itself and for an area box.
    var drawn: PixelRect?
    init(
        id: UUID = UUID(), rect: PixelRect, style: RedactStyle, target: RedactTarget = .area,
        tint: RedactTint = .gray, strength: Double = 1, drawn: PixelRect? = nil
    ) {
        self.id = id
        self.rect = rect
        self.style = style
        self.target = target
        self.tint = tint
        self.strength = min(max(strength, 0), 1)
        self.drawn = drawn
    }

    private enum CodingKeys: String, CodingKey { case id, rect, style, target, tint, strength, drawn }

    /// Edits saved before tints or a blur strength existed open with a gray bar at full strength.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        rect = try c.decode(PixelRect.self, forKey: .rect)
        style = try c.decode(RedactStyle.self, forKey: .style)
        target = try c.decode(RedactTarget.self, forKey: .target)
        tint = try c.decodeIfPresent(RedactTint.self, forKey: .tint) ?? .gray
        strength = min(max(try c.decodeIfPresent(Double.self, forKey: .strength) ?? 1, 0), 1)
        drawn = try c.decodeIfPresent(PixelRect.self, forKey: .drawn)
    }
}

/// The editable part of a document. The source image is stored once beside it, so this is all a saved edit needs to encode.
struct DocumentState: Codable, Equatable, Sendable {
    var crop: PixelRect
    var backdrop: Backdrop?
    var redactions: [Redaction]
    /// Clockwise quarter turns from the source. Crop and redactions are in that orientation. Old saves omit it.
    var quarters: Int

    init(crop: PixelRect, backdrop: Backdrop?, redactions: [Redaction], quarters: Int = 0) {
        self.crop = crop
        self.backdrop = backdrop
        self.redactions = redactions
        self.quarters = quarters
    }

    private enum CodingKeys: String, CodingKey { case crop, backdrop, redactions, quarters }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        crop = try c.decode(PixelRect.self, forKey: .crop)
        backdrop = try c.decodeIfPresent(Backdrop.self, forKey: .backdrop)
        redactions = try c.decode([Redaction].self, forKey: .redactions)
        quarters = try c.decodeIfPresent(Int.self, forKey: .quarters) ?? 0
    }
}

/// The whole edit. A value: undo is a stack of these. Redactions burn in only at render time.
struct ShotDocument: Equatable, Sendable {
    let source: SourceImage
    var crop: PixelRect
    var backdrop: Backdrop?
    var redactions: [Redaction]
    var quarters: Int

    init(source: SourceImage, backdrop: Backdrop? = nil) {
        self.source = source
        self.crop = PixelRect(source.pixelSize)
        self.backdrop = backdrop
        self.redactions = []
        self.quarters = 0
    }

    init(source: SourceImage, state: DocumentState) {
        self.source = source
        self.crop = state.crop
        self.backdrop = state.backdrop
        self.redactions = state.redactions
        self.quarters = state.quarters
    }

    var state: DocumentState {
        DocumentState(crop: crop, backdrop: backdrop, redactions: redactions, quarters: quarters)
    }
}
