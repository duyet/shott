import CoreGraphics
import CoreText
import UIKit

/// Where a note's words, its pill or bands, and its box fall. The renderer, the hit test and the overlay's handle all
/// read it, so they cannot disagree. Lines break only where the words have a new line. The local space is the
/// note's own: y down, the box centered on the origin, before the turn. `transform` takes it to the picture.
struct TextNoteLayout {
    struct Line {
        let line: CTLine
        /// Where the line's baseline starts, in local space.
        let origin: CGPoint
        let width: CGFloat
        /// The highlight style's marker band behind this line, in local space. Empty for a blank line.
        let band: CGRect
    }

    let fontSize: CGFloat
    let lines: [Line]
    /// The note's whole box, padding included, in local space.
    let box: CGRect
    /// The label's pill corner.
    let cornerRadius: CGFloat
    /// Local space to picture pixels: the turn, then the move to the center.
    let transform: CGAffineTransform

    /// The letters' share of the picture's short side that the size slider's 0...1 spans. The smallest share is also
    /// the smallest a note can be.
    static let sizeRange: ClosedRange<Double> = 0.02...0.12

    /// The biggest size a note can have: letters as tall as the picture's short side. The corner handle reaches it.
    static let maxSize = (1 - sizeRange.lowerBound) / (sizeRange.upperBound - sizeRange.lowerBound)

    /// The font size in picture pixels for a size, so a note keeps its weight on any size of picture.
    static func fontSize(_ size: Double, shortSide: Double) -> Double {
        let share = sizeRange.lowerBound + min(max(size, 0), maxSize) * (sizeRange.upperBound - sizeRange.lowerBound)
        return max(share * shortSide, 4)
    }

    /// The size that gives `fontSize` pixels, for a handle that sizes a note by dragging.
    static func size(forFontSize fontSize: Double, shortSide: Double) -> Double {
        let share = fontSize / max(shortSide, 1)
        let size = (share - sizeRange.lowerBound) / (sizeRange.upperBound - sizeRange.lowerBound)
        return min(max(size, 0), maxSize)
    }

    /// The biggest size at which `note`, with its words and turn, still fits in `area` (picture pixels). The box
    /// grows nearly in step with the letters, but a system font's width is not exactly proportional to its size, so
    /// the first estimate is laid out again and rescaled until it settles.
    static func largestSize(of note: TextNote, fitting area: CGSize, shortSide: Double) -> Double {
        var probe = note
        for _ in 0..<4 {
            let bounds = TextNoteLayout(probe, shortSide: shortSide).bounds
            guard bounds.width > 0, bounds.height > 0 else { return maxSize }
            let grow = min(area.width / bounds.width, area.height / bounds.height)
            probe.size = size(forFontSize: fontSize(probe.size, shortSide: shortSide) * grow, shortSide: shortSide)
        }
        return probe.size
    }

    init(_ note: TextNote, shortSide: Double) {
        let size = CGFloat(Self.fontSize(note.size, shortSide: shortSide))
        let font = Self.font(note.font, size: size)
        let ascent = CTFontGetAscent(font)
        let descent = CTFontGetDescent(font)
        let lineHeight = ascent + descent
        let step = lineHeight + size * 0.08
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]
        let measured = note.string.split(separator: "\n", omittingEmptySubsequences: false).map { text in
            let line = CTLineCreateWithAttributedString(
                NSAttributedString(string: String(text), attributes: attributes))
            let width =
                CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
                - CGFloat(
                    CTLineGetTrailingWhitespaceWidth(line))
            return (line: line, width: max(width, 0))
        }
        // An empty note still has a box, so the overlay can show where the words will go.
        let contentWidth = max(measured.map(\.width).max() ?? 0, size * 0.5)
        let contentHeight = CGFloat(measured.count) * step - (step - lineHeight)
        let padding = Self.padding(note.style, fontSize: size)
        let box = CGRect(
            x: -contentWidth / 2 - padding.width, y: -contentHeight / 2 - padding.height,
            width: contentWidth + 2 * padding.width, height: contentHeight + 2 * padding.height)
        let bandPadding = CGSize(width: size * 0.2, height: size * 0.04)
        lines = measured.enumerated().map { index, entry in
            let top = box.minY + padding.height + CGFloat(index) * step
            let x: CGFloat =
                switch note.align {
                case .leading: -contentWidth / 2
                case .center: -entry.width / 2
                case .trailing: contentWidth / 2 - entry.width
                }
            let band =
                entry.width > 0
                ? CGRect(x: x, y: top, width: entry.width, height: lineHeight)
                    .insetBy(dx: -bandPadding.width, dy: -bandPadding.height) : .zero
            return Line(line: entry.line, origin: CGPoint(x: x, y: top + ascent), width: entry.width, band: band)
        }
        fontSize = size
        self.box = box
        cornerRadius = min(size * 0.35, box.height / 2)
        transform = CGAffineTransform(translationX: note.center.x, y: note.center.y).rotated(by: note.rotation)
    }

    /// The room around the words: the label's pill, the edge of the plain and outline styles, the highlight's bands.
    /// The editor's text view takes the same room, so its caret sits on the drawn words.
    static func padding(_ style: TextStyle, fontSize size: CGFloat) -> CGSize {
        switch style {
        case .label: CGSize(width: size * 0.45, height: size * 0.22)
        case .plain: CGSize(width: size * 0.12, height: size * 0.12)
        case .outline: CGSize(width: size * 0.16, height: size * 0.16)
        case .highlight: CGSize(width: size * 0.2, height: size * 0.04)
        }
    }

    /// The box's corners in the picture, clockwise from the top leading one. The last is where the overlay's
    /// handle sits.
    var corners: [CGPoint] { corners(margin: 0) }

    /// The corners of the box grown by `margin` pixels on every side.
    func corners(margin: CGFloat) -> [CGPoint] {
        let grown = box.insetBy(dx: -margin, dy: -margin)
        return [
            CGPoint(x: grown.minX, y: grown.minY), CGPoint(x: grown.maxX, y: grown.minY),
            CGPoint(x: grown.maxX, y: grown.maxY), CGPoint(x: grown.minX, y: grown.maxY),
        ].map { $0.applying(transform) }
    }

    /// The upright rectangle the turned box fits in, in picture pixels.
    var bounds: CGRect {
        let points = corners
        let xs = points.map(\.x), ys = points.map(\.y)
        return CGRect(
            x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    /// Whether a point in picture pixels is inside the turned box, grown by `margin` pixels.
    func contains(_ point: CGPoint, margin: CGFloat = 0) -> Bool {
        box.insetBy(dx: -margin, dy: -margin).contains(point.applying(transform.inverted()))
    }

    /// The words' outlines in local space, for the edge the plain and outline styles draw under them. Glyphs that
    /// have no outline, such as emoji, add nothing.
    var glyphPath: CGPath {
        let path = CGMutablePath()
        for entry in lines {
            guard let runs = CTLineGetGlyphRuns(entry.line) as? [CTRun] else { continue }
            for run in runs {
                let attributes = CTRunGetAttributes(run) as NSDictionary
                guard let value = attributes[kCTFontAttributeName as String] else { continue }
                let font = value as! CTFont
                let count = CTRunGetGlyphCount(run)
                var glyphs = [CGGlyph](repeating: 0, count: count)
                var positions = [CGPoint](repeating: .zero, count: count)
                CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
                CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
                for index in 0..<count {
                    guard let glyph = CTFontCreatePathForGlyph(font, glyphs[index], nil) else { continue }
                    // Glyph outlines are y up. The local space is y down.
                    let place = CGAffineTransform(
                        a: 1, b: 0, c: 0, d: -1, tx: entry.origin.x + positions[index].x,
                        ty: entry.origin.y - positions[index].y)
                    path.addPath(glyph, transform: place)
                }
            }
        }
        return path
    }

    /// The typeface at `size` pixels, bold or heavy so the words read at a glance.
    static func font(_ font: TextFont, size: CGFloat) -> CTFont {
        uiFont(font, size: size) as CTFont
    }

    /// The same typeface as a `UIFont`, for the text view a note is typed in.
    static func uiFont(_ font: TextFont, size: CGFloat) -> UIFont {
        let system: UIFont
        switch font {
        case .hand:
            system = UIFont(name: "Noteworthy-Bold", size: size) ?? .systemFont(ofSize: size, weight: .bold)
        case .mono:
            system = .monospacedSystemFont(ofSize: size, weight: .bold)
        case .rounded, .sans, .serif:
            let base = UIFont.systemFont(ofSize: size, weight: font == .rounded ? .heavy : .bold)
            let design: UIFontDescriptor.SystemDesign =
                switch font {
                case .rounded: .rounded
                case .serif: .serif
                default: .default
                }
            system = base.fontDescriptor.withDesign(design).map { UIFont(descriptor: $0, size: size) } ?? base
        }
        return system
    }
}
