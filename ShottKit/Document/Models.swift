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
    /// wallpaperID names an asset in Wallpapers.xcassets. blur 0...1.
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

enum RedactStyle: String, Codable, CaseIterable, Sendable {
    /// A heavy blur confined to the covered pixels. Strong enough that text inside cannot be read back.
    case blur
    case pixelate
    /// A flat bar in the tint color, the classic black-out. Nothing of the covered pixels is left.
    case solid
    /// Fills from the surrounding edges, so nothing of the covered pixels is left.
    case erase
}

enum RedactTarget: Codable, Equatable, Hashable, Sendable {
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

/// A point in image pixels in the turned frame, origin top-left. Fractions of a pixel are kept, so a curve stays
/// smooth.
struct PixelPoint: Codable, Equatable, Hashable, Sendable {
    var x: Double
    var y: Double
    init(x: Double, y: Double) { self.x = x; self.y = y }
    init(_ point: CGPoint) { self.init(x: Double(point.x), y: Double(point.y)) }
    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

enum ArrowStyle: String, Codable, CaseIterable, Sendable {
    case bold
    /// The bold shape, hollow: an edge in the tint around a fill in the edge color, light unless one is picked.
    case outline
    case line
    case double
}

/// An arrow drawn over the screenshot. Its points are in the turned frame, as redaction rects are, and may fall outside
/// the picture, on the backdrop.
struct Arrow: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    var start: PixelPoint
    /// The point the curve passes through at its middle, where the middle handle sits. On the line from start to
    /// end the arrow is straight.
    var control: PixelPoint
    var end: PixelPoint
    var style: ArrowStyle
    /// How thick, 0...1. `ArrowGeometry.lineWidth` maps it to pixels of the picture, so arrows scale with it.
    var width: Double
    var tint: RedactTint
    /// The color of the thin edge under the tint. Nil, the default and what older edits open with, picks white or ink
    /// to contrast with the tint (`ArrowRenderer.contrast(of:)`).
    var edge: RedactTint?

    static let defaultWidth = 0.4

    init(
        id: UUID = UUID(), start: PixelPoint, control: PixelPoint? = nil, end: PixelPoint, style: ArrowStyle = .bold,
        width: Double = Arrow.defaultWidth, tint: RedactTint = .coral, edge: RedactTint? = nil
    ) {
        self.id = id
        self.start = start
        self.control = control ?? PixelPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        self.end = end
        self.style = style
        self.width = min(max(width, 0), 1)
        self.tint = tint
        self.edge = edge
    }
}

enum StrokeKind: String, Codable, CaseIterable, Sendable {
    case pen
    /// A see-through highlighter that darkens what is under it, so the words under it stay readable.
    case marker
}

/// A line drawn with a finger. Its points are in image pixels in the turned frame, as arrow points are, and may fall
/// outside the picture, on the backdrop. They are simplified once, when the finger lifts (`StrokeGeometry.simplified`).
struct Stroke: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    var kind: StrokeKind
    var points: [PixelPoint]
    /// How thick, 0...1. `StrokeGeometry.lineWidth` maps it to a share of the picture's short side for the kind, so
    /// a stroke scales with the picture.
    var width: Double
    var tint: RedactTint

    static let defaultWidth = 0.3

    init(
        id: UUID = UUID(), kind: StrokeKind = .pen, points: [PixelPoint], width: Double = Stroke.defaultWidth,
        tint: RedactTint = .coral
    ) {
        self.id = id
        self.kind = kind
        self.points = points
        self.width = min(max(width, 0), 1)
        self.tint = tint
    }
}

enum TextStyle: String, Codable, CaseIterable, Sendable {
    /// A rounded pill in the tint, with the words in ink or white, whichever reads on it. Reads on any screenshot.
    case label
    /// The words in the tint, over a thin contrasting edge and a soft shadow, as arrows are.
    case plain
    case outline
    case highlight
}

enum TextFont: String, Codable, CaseIterable, Sendable {
    case rounded, sans, serif, mono, hand
}

enum TextAlign: String, Codable, CaseIterable, Sendable {
    case leading, center, trailing
}

/// Words placed on the screenshot or the backdrop around it. The center is in the turned frame, as arrow points are,
/// and may fall outside the picture. A turn of the picture moves the center and keeps the words upright.
struct TextNote: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    var string: String
    var center: PixelPoint
    /// How big. 0...1 is the size slider's span; the corner handle can take it higher, up to `TextNoteLayout.maxSize`.
    /// `TextNoteLayout.fontSize` maps it to a share of the picture's short side, so a note scales with the picture.
    var size: Double
    /// Clockwise, in radians.
    var rotation: Double
    var style: TextStyle
    var font: TextFont
    var align: TextAlign
    var tint: RedactTint

    static let defaultSize = 0.35
    /// The words a new note holds until they are edited, so a note is on the picture before anything is typed.
    static let placeholder = "Text"

    init(
        id: UUID = UUID(), string: String, center: PixelPoint, size: Double = TextNote.defaultSize,
        rotation: Double = 0, style: TextStyle = .label, font: TextFont = .rounded, align: TextAlign = .center,
        tint: RedactTint = .coral
    ) {
        self.id = id
        self.string = string
        self.center = center
        self.size = min(max(size, 0), TextNoteLayout.maxSize)
        self.rotation = rotation
        self.style = style
        self.font = font
        self.align = align
        self.tint = tint
    }

    var isBlank: Bool { string.allSatisfy(\.isWhitespace) }
}

/// A line, an arrow or a note: the marks drawn over the screenshots. They stack in an order the user can change
/// (`ShotImage.marks`).
enum Mark: Equatable, Sendable {
    case stroke(Stroke)
    case arrow(Arrow)
    case note(TextNote)

    var id: UUID {
        switch self {
        case .stroke(let stroke): stroke.id
        case .arrow(let arrow): arrow.id
        case .note(let note): note.id
        }
    }
}

struct Arrangement: Codable, Equatable, Hashable, Sendable {
    enum Style: String, Codable, CaseIterable, Sendable {
        case row
        case column
        case grid
        /// Overlapping by about a third with a small alternating tilt, later screenshots on top.
        case cascade
    }

    enum Align: String, Codable, CaseIterable, Sendable { case start, center, end }

    var style: Style
    /// The space between screenshots, 0...1, a share of the median screenshot's short side.
    var gap: Double
    var align: Align
    var matchSizes: Bool

    init(style: Style = .row, gap: Double = 0.3, align: Align = .center, matchSizes: Bool = true) {
        self.style = style
        self.gap = min(max(gap, 0), 1)
        self.align = align
        self.matchSizes = matchSizes
    }
}

/// How far a screenshot sits from where its arrangement puts it, as a share of the canvas: 1 is the canvas's whole
/// width or height. A share keeps the move through a new size, padding or aspect. `Layout.composition` holds the
/// card inside the canvas. One screenshot ignores it.
struct ImageOffset: Codable, Equatable, Hashable, Sendable {
    var x: Double
    var y: Double

    static let zero = ImageOffset(x: 0, y: 0)
}

struct ImageState: Codable, Equatable, Sendable {
    var id: UUID
    var crop: PixelRect
    var redactions: [Redaction]
    /// Clockwise quarter turns from the source. Crop and redactions are in that orientation. Old saves omit it.
    var quarters: Int
    /// Drawn over every screenshot, on the canvas, placed through this one's place. Edits saved before arrows existed
    /// omit it.
    var arrows: [Arrow]
    /// Drawn over the arrows. Edits saved before text existed omit it.
    var texts: [TextNote]
    /// Drawn under the arrows, markers first. Edits saved before drawing existed omit it.
    var strokes: [Stroke]
    /// Edits saved before a screenshot could be moved by itself omit it.
    var offset: ImageOffset
    /// Edits saved before a screenshot could be resized or turned by itself omit them, and decode as 1 and 0.
    var scale: Double
    var rotation: Double
    /// The ids of the lines, arrows and notes bottom to top, once one was brought to the front or sent to the back
    /// (`ShotImage.marks`). Edits saved before marks could be reordered omit it.
    var markOrder: [UUID]

    /// The screenshot of an edit saved before an edit could hold several. Its pixels are `source.png`.
    static let legacyID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    init(
        id: UUID, crop: PixelRect, redactions: [Redaction], quarters: Int = 0, arrows: [Arrow] = [],
        texts: [TextNote] = [], strokes: [Stroke] = [], offset: ImageOffset = .zero, scale: Double = 1,
        rotation: Double = 0, markOrder: [UUID] = []
    ) {
        self.id = id
        self.crop = crop
        self.redactions = redactions
        self.quarters = quarters
        self.arrows = arrows
        self.texts = texts
        self.strokes = strokes
        self.offset = offset
        self.scale = scale
        self.rotation = rotation
        self.markOrder = markOrder
    }

    private enum CodingKeys: String, CodingKey {
        case id, crop, redactions, quarters, arrows, texts, strokes, offset, scale, rotation, markOrder
    }

    /// Also reads the top level of an edit saved before an edit could hold several, which has no id.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? Self.legacyID
        crop = try c.decode(PixelRect.self, forKey: .crop)
        redactions = try c.decode([Redaction].self, forKey: .redactions)
        quarters = try c.decodeIfPresent(Int.self, forKey: .quarters) ?? 0
        arrows = try c.decodeIfPresent([Arrow].self, forKey: .arrows) ?? []
        texts = try c.decodeIfPresent([TextNote].self, forKey: .texts) ?? []
        strokes = try c.decodeIfPresent([Stroke].self, forKey: .strokes) ?? []
        offset = try c.decodeIfPresent(ImageOffset.self, forKey: .offset) ?? .zero
        scale = try c.decodeIfPresent(Double.self, forKey: .scale) ?? 1
        rotation = try c.decodeIfPresent(Double.self, forKey: .rotation) ?? 0
        markOrder = try c.decodeIfPresent([UUID].self, forKey: .markOrder) ?? []
    }
}

/// The editable part of a document. The screenshots are stored once beside it, so this is all a saved edit needs to
/// encode.
struct DocumentState: Codable, Equatable, Sendable {
    var images: [ImageState]
    var backdrop: Backdrop?
    var arrangement: Arrangement
    /// The screenshot the tools were on. An edit saved before this was kept omits it and opens on the first screenshot.
    var activeImageID: UUID?

    init(
        images: [ImageState], backdrop: Backdrop?, arrangement: Arrangement = Arrangement(),
        activeImageID: UUID? = nil
    ) {
        self.images = images
        self.backdrop = backdrop
        self.arrangement = arrangement
        self.activeImageID = activeImageID
    }

    private enum CodingKeys: String, CodingKey { case images, backdrop, arrangement, activeImageID }

    /// An edit saved before an edit could hold several screenshots keeps its one screenshot's fields at the top.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if c.contains(.images) {
            images = try c.decode([ImageState].self, forKey: .images)
            guard !images.isEmpty else {
                throw DecodingError.dataCorruptedError(
                    forKey: .images, in: c, debugDescription: "An edit holds at least one screenshot")
            }
        } else {
            images = [try ImageState(from: decoder)]
        }
        backdrop = try c.decodeIfPresent(Backdrop.self, forKey: .backdrop)
        arrangement = try c.decodeIfPresent(Arrangement.self, forKey: .arrangement) ?? Arrangement()
        activeImageID = try c.decodeIfPresent(UUID.self, forKey: .activeImageID)
    }
}

/// One screenshot in an edit, with everything drawn on it. Redactions, strokes, arrows and text are drawn only at
/// render time.
struct ShotImage: Identifiable, Equatable, Sendable {
    let id: UUID
    let source: SourceImage
    var crop: PixelRect
    var redactions: [Redaction]
    var quarters: Int
    var arrows: [Arrow]
    var texts: [TextNote]
    var strokes: [Stroke]
    /// Where a drag put this screenshot, away from its place in the arrangement. Zero until it is moved.
    var offset: ImageOffset
    /// Its size against the size the arrangement gives it, about the card's center. 1 until it is resized.
    var scale: Double
    /// Its own turn, clockwise in radians about the card's center, over the arrangement's tilt. 0 until it is turned.
    var rotation: Double
    /// How the marks stack once one was reordered (`marks`). Empty until then.
    var markOrder: [UUID]

    init(id: UUID = UUID(), source: SourceImage) {
        self.id = id
        self.source = source
        self.crop = PixelRect(source.pixelSize)
        self.redactions = []
        self.quarters = 0
        self.arrows = []
        self.texts = []
        self.strokes = []
        self.offset = .zero
        self.scale = 1
        self.rotation = 0
        self.markOrder = []
    }

    init(source: SourceImage, state: ImageState) {
        self.id = state.id
        self.source = source
        self.crop = state.crop
        self.redactions = state.redactions
        self.quarters = state.quarters
        self.arrows = state.arrows
        self.texts = state.texts
        self.strokes = state.strokes
        self.offset = state.offset
        self.scale = state.scale
        self.rotation = state.rotation
        self.markOrder = state.markOrder
    }

    /// The same screenshot with every edit on it, under a new id. Its boxes, lines, arrows and notes get new ids too,
    /// so the copy is not the same mark. The pixels are shared, never copied.
    func duplicated() -> ShotImage {
        var copy = state
        copy.id = UUID()
        var ids: [UUID: UUID] = [:]
        func fresh(_ id: UUID) -> UUID {
            if let made = ids[id] { return made }
            let made = UUID()
            ids[id] = made
            return made
        }
        copy.redactions = copy.redactions.map { old in
            Redaction(
                id: fresh(old.id), rect: old.rect, style: old.style, target: old.target, tint: old.tint,
                strength: old.strength, drawn: old.drawn)
        }
        copy.strokes = copy.strokes.map { old in
            Stroke(id: fresh(old.id), kind: old.kind, points: old.points, width: old.width, tint: old.tint)
        }
        copy.arrows = copy.arrows.map { old in
            Arrow(
                id: fresh(old.id), start: old.start, control: old.control, end: old.end, style: old.style,
                width: old.width, tint: old.tint, edge: old.edge)
        }
        copy.texts = copy.texts.map { old in
            TextNote(
                id: fresh(old.id), string: old.string, center: old.center, size: old.size, rotation: old.rotation,
                style: old.style, font: old.font, align: old.align, tint: old.tint)
        }
        copy.markOrder = copy.markOrder.map(fresh)
        return ShotImage(source: source, state: copy)
    }

    var state: ImageState {
        ImageState(
            id: id, crop: crop, redactions: redactions, quarters: quarters, arrows: arrows, texts: texts,
            strokes: strokes, offset: offset, scale: scale, rotation: rotation, markOrder: markOrder)
    }

    /// Whether it was moved, resized or turned away from where its arrangement puts it.
    var isAdjusted: Bool { offset != .zero || scale != 1 || rotation != 0 }

    /// Puts it back where its arrangement puts it, at that size and angle.
    mutating func resetAdjustments() {
        offset = .zero
        scale = 1
        rotation = 0
    }

    /// The lines, arrows and notes bottom to top, the order `Renderer.render` draws them in. With no order of its own
    /// (`markOrder` empty, as in every edit saved before marks could be reordered) that is markers, pens, arrows, then
    /// notes, each kind in the order it was added. Otherwise the marks `markOrder` lists come first, in its order, and
    /// a mark added since lies over them, in that same order by kind. An id of a mark no longer here is skipped.
    var marks: [Mark] {
        let byKind: [Mark] =
            strokes.filter { $0.kind == .marker }.map(Mark.stroke) + strokes.filter { $0.kind == .pen }.map(Mark.stroke)
            + arrows.map(Mark.arrow) + texts.map(Mark.note)
        guard !markOrder.isEmpty else { return byKind }
        var rank: [UUID: Int] = [:]
        for (index, id) in markOrder.enumerated() where rank[id] == nil { rank[id] = index }
        let listed = byKind.filter { rank[$0.id] != nil }.sorted { rank[$0.id, default: 0] < rank[$1.id, default: 0] }
        return listed + byKind.filter { rank[$0.id] == nil }
    }

    /// The marks drawn over the mark `id`, bottom to top. Empty when it is on top or not here.
    func marks(over id: UUID) -> [Mark] {
        Array(marks.drop { $0.id != id }.dropFirst())
    }

    /// Whether `id` is a mark here with another drawn over it, so Bring to front would change something.
    func canBringToFront(_ id: UUID) -> Bool {
        let ids = marks.map(\.id)
        return ids.contains(id) && ids.last != id
    }

    /// Whether `id` is a mark here with another drawn under it, so Send to back would change something.
    func canSendToBack(_ id: UUID) -> Bool {
        let ids = marks.map(\.id)
        return ids.contains(id) && ids.first != id
    }

    /// Draws the mark over every other mark of this screenshot. The whole order is written out, so a mark added later
    /// lies over this one.
    mutating func bringToFront(_ id: UUID) {
        restack(id) { ids in ids.append(id) }
    }

    /// Draws the mark under every other mark of this screenshot.
    mutating func sendToBack(_ id: UUID) {
        restack(id) { ids in ids.insert(id, at: 0) }
    }

    private mutating func restack(_ id: UUID, _ place: (inout [UUID]) -> Void) {
        var ids = marks.map(\.id)
        guard let index = ids.firstIndex(of: id) else { return }
        ids.remove(at: index)
        place(&ids)
        markOrder = ids
    }

    /// Takes out the lines, arrows and notes with these ids.
    mutating func removeMarks(_ ids: Set<UUID>) {
        strokes.removeAll { ids.contains($0.id) }
        arrows.removeAll { ids.contains($0.id) }
        texts.removeAll { ids.contains($0.id) }
    }
}

/// The whole edit: one to `maxImages` screenshots on one backdrop. A value: undo is a stack of these.
struct ShotDocument: Equatable, Sendable {
    static let maxImages = 6

    /// Never empty.
    private(set) var images: [ShotImage]
    var backdrop: Backdrop?
    var arrangement: Arrangement
    /// The screenshot the tools act on. Always one of `images`.
    private(set) var activeImageID: UUID

    init(source: SourceImage, backdrop: Backdrop? = nil) {
        self.init(images: [ShotImage(source: source)], backdrop: backdrop)
    }

    init(images: [ShotImage], backdrop: Backdrop? = nil, arrangement: Arrangement = Arrangement()) {
        precondition(!images.isEmpty, "An edit holds at least one screenshot")
        self.images = images
        self.backdrop = backdrop
        self.arrangement = arrangement
        self.activeImageID = images[0].id
    }

    var state: DocumentState {
        DocumentState(
            images: images.map(\.state), backdrop: backdrop, arrangement: arrangement, activeImageID: activeImageID)
    }

    private var activeIndex: Int { images.firstIndex { $0.id == activeImageID } ?? 0 }

    var activeImage: ShotImage {
        get { images[activeIndex] }
        set { images[activeIndex] = newValue }
    }

    /// Makes another of the edit's screenshots the one the tools act on. An id the edit does not hold changes nothing.
    mutating func activate(_ id: UUID) {
        guard images.contains(where: { $0.id == id }) else { return }
        activeImageID = id
    }

    var canAddImage: Bool { images.count < Self.maxImages }

    var hasAdjustedImages: Bool { images.contains(where: \.isAdjusted) }

    mutating func resetImageAdjustments() {
        for index in images.indices { images[index].resetAdjustments() }
    }

    /// Adds a screenshot after the others, or at `index`, and makes it active. Nothing changes when the edit is full.
    @discardableResult
    mutating func insert(_ image: ShotImage, at index: Int? = nil) -> Bool {
        guard canAddImage, !images.contains(where: { $0.id == image.id }) else { return false }
        images.insert(image, at: min(max(index ?? images.count, 0), images.count))
        activeImageID = image.id
        return true
    }

    /// Takes a screenshot out. The last one always stays. When the active one goes, its neighbor becomes active. A
    /// screenshot left alone sits where the backdrop puts it, so its own move, size and turn are dropped.
    mutating func remove(_ id: UUID) {
        guard images.count > 1, let index = images.firstIndex(where: { $0.id == id }) else { return }
        images.remove(at: index)
        if images.count == 1 { images[0].resetAdjustments() }
        if activeImageID == id { activeImageID = images[min(index, images.count - 1)].id }
    }

    mutating func move(_ id: UUID, to index: Int) {
        guard let from = images.firstIndex(where: { $0.id == id }) else { return }
        let image = images.remove(at: from)
        images.insert(image, at: min(max(index, 0), images.count))
    }

    /// Whether `id` is a screenshot here with another drawn over it, so Bring to front would change something.
    func canBringToFront(image id: UUID) -> Bool {
        images.contains { $0.id == id } && images.last?.id != id
    }

    /// Whether `id` is a screenshot here with another drawn under it, so Send to back would change something.
    func canSendToBack(image id: UUID) -> Bool {
        images.contains { $0.id == id } && images.first?.id != id
    }

    /// Draws a screenshot over the others: `Renderer` draws them in order, so the last is on top.
    mutating func bringToFront(image id: UUID) {
        guard canBringToFront(image: id) else { return }
        move(id, to: images.count - 1)
    }

    /// Draws a screenshot under the others.
    mutating func sendToBack(image id: UUID) {
        guard canSendToBack(image: id) else { return }
        move(id, to: 0)
    }

    mutating func replace(_ id: UUID, with image: ShotImage) {
        guard let index = images.firstIndex(where: { $0.id == id }), !images.contains(where: { $0.id == image.id })
        else { return }
        images[index] = image
        activeImageID = image.id
    }

    /// Changes the screenshot with this id, wherever it is and whichever is active. An id the edit no longer holds
    /// changes nothing.
    mutating func updateImage(_ id: UUID, _ change: (inout ShotImage) -> Void) {
        guard let index = images.firstIndex(where: { $0.id == id }) else { return }
        change(&images[index])
    }
}
