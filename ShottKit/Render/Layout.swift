import CoreGraphics
import Foundation

/// Where one screenshot of an edit lands on the canvas, in canvas pixels with a top-left origin.
struct Placement: Equatable, Sendable {
    let imageID: UUID
    var crop: PixelRect
    var imageRect: CGRect
    var cardRect: CGRect
    /// Clockwise, in radians, about the card's center: a cascade's tilt plus the screenshot's own turn
    /// (`ShotImage.rotation`).
    var rotation: Double

    var scale: Double { Double(imageRect.width) / Double(max(crop.width, 1)) }

    var transform: CGAffineTransform {
        CGAffineTransform(translationX: cardRect.midX, y: cardRect.midY).rotated(by: rotation)
            .translatedBy(x: -cardRect.midX, y: -cardRect.midY)
    }

    /// The point of the canvas, in crop-relative pixels of the turned frame: the inverse of drawing the screenshot.
    func imagePoint(of canvasPoint: CGPoint) -> CGPoint {
        let flat = canvasPoint.applying(transform.inverted())
        return CGPoint(
            x: (flat.x - imageRect.minX) / scale + CGFloat(crop.x),
            y: (flat.y - imageRect.minY) / scale + CGFloat(crop.y))
    }

    func canvasPoint(of imagePoint: CGPoint) -> CGPoint {
        CGPoint(
            x: imageRect.minX + (imagePoint.x - CGFloat(crop.x)) * scale,
            y: imageRect.minY + (imagePoint.y - CGFloat(crop.y)) * scale
        ).applying(transform)
    }

    func contains(_ canvasPoint: CGPoint) -> Bool {
        cardRect.contains(canvasPoint.applying(transform.inverted()))
    }
}

/// The canvas of an edit and where each screenshot lands on it, in the order of `ShotDocument.images`, which is the
/// order they are drawn in.
struct Composition: Equatable, Sendable {
    var size: PixelSize
    var placements: [Placement]
    /// The box around every card where the arrangement puts it, which a drag on the backdrop moves. A screenshot
    /// moved, resized or turned by itself (`ShotImage.offset`, `scale`, `rotation`) may sit outside it.
    var group: CGRect

    func placement(at canvasPoint: CGPoint) -> Placement? {
        placements.last { $0.contains(canvasPoint) }
    }

    func placement(of imageID: UUID) -> Placement? {
        placements.first { $0.imageID == imageID }
    }
}

/// The canvas a picture drag started on. While the finger is down the cards move inside this size, so the
/// picture follows the finger and is not rebuilt and recentered on every touch. Letting go frames it again.
struct CompositionHold: Equatable, Sendable {
    var size: PixelSize
    var offsets: [UUID: ImageOffset]
    var backdropOffsetX: Double
    var backdropOffsetY: Double
}

enum Layout {
    static let maxPaddingFraction = 0.3
    static let gapFraction = 0.25
    static let cascadeOverlap = 1.0 / 3.0
    static let cascadeTilt = 3.0 * .pi / 180
    static let insetFraction = 0.12

    /// Output canvas in pixels, where the cropped screenshot lands on it, and the card around it (origin top-left).
    /// `imageRect` is always the screenshot's own pixels. The card is the screenshot plus the inset margin on every
    /// side, and the padding is the space around the card. With no inset the card is the image rect.
    static func canvas(for image: ShotImage, backdrop: Backdrop?) -> (
        size: PixelSize, imageRect: CGRect, cardRect: CGRect
    ) {
        let crop = effectiveCrop(image)
        guard let backdrop else {
            let rect = CGRect(x: 0, y: 0, width: crop.width, height: crop.height)
            return (PixelSize(width: crop.width, height: crop.height), rect, rect)
        }

        let shortSide = Double(min(crop.width, crop.height))
        let padding = Int((clamp(backdrop.padding, 0, 1) * maxPaddingFraction * shortSide).rounded())
        let inset = Int((clamp(backdrop.inset, 0, 1) * insetFraction * shortSide).rounded())
        let cardWidth = crop.width + 2 * inset
        let cardHeight = crop.height + 2 * inset
        var width = cardWidth + 2 * padding
        var height = cardHeight + 2 * padding

        if let ratio = ratio(of: backdrop.aspect) {
            if Double(width) / Double(height) < ratio {
                width = Int((Double(height) * ratio).rounded(.up))
            } else {
                height = Int((Double(width) / ratio).rounded(.up))
            }
        }

        let freeX = Double(width - cardWidth)
        let freeY = Double(height - cardHeight)
        let x = Int((freeX / 2 * (1 + clamp(backdrop.offsetX, -1, 1))).rounded())
        let y = Int((freeY / 2 * (1 + clamp(backdrop.offsetY, -1, 1))).rounded())
        return (
            PixelSize(width: width, height: height),
            CGRect(x: x + inset, y: y + inset, width: crop.width, height: crop.height),
            CGRect(x: x, y: y, width: cardWidth, height: cardHeight)
        )
    }

    /// Every screenshot of the edit laid out by its arrangement on one backdrop. One screenshot is laid out by
    /// `canvas(for:backdrop:)`, so its pixels never change with the arrangement, and its own move, size and turn are
    /// ignored.
    static func composition(for doc: ShotDocument, holding hold: CompositionHold? = nil) -> Composition {
        if let hold { return composition(holding: hold, doc: doc) }
        if doc.images.count == 1 {
            let image = doc.images[0]
            let layout = canvas(for: image, backdrop: doc.backdrop)
            return Composition(
                size: layout.size,
                placements: [
                    Placement(
                        imageID: image.id, crop: effectiveCrop(image), imageRect: layout.imageRect,
                        cardRect: layout.cardRect, rotation: 0)
                ], group: layout.cardRect)
        }
        let crops = doc.images.map(effectiveCrop)
        let arrangement = doc.arrangement
        let scales = matchedScales(
            crops.map { PixelSize(width: $0.width, height: $0.height) }, arrangement: arrangement)
        let sizes = zip(crops, scales).map { CGSize(width: Double($0.width) * $1, height: Double($0.height) * $1) }
        let reference = median(sizes.map { Double(min($0.width, $0.height)) })
        let inset = (doc.backdrop.map { clamp($0.inset, 0, 1) } ?? 0) * insetFraction * reference
        let gap = clamp(arrangement.gap, 0, 1) * gapFraction * reference
        let cards = sizes.map { CGSize(width: $0.width + 2 * inset, height: $0.height + 2 * inset) }
        let (origins, rotations) = arranged(cards, arrangement: arrangement, gap: gap)

        var placements = doc.images.indices.map { index -> Placement in
            let card = CGRect(origin: origins[index], size: cards[index])
            return Placement(
                imageID: doc.images[index].id, crop: crops[index], imageRect: card.insetBy(dx: inset, dy: inset),
                cardRect: card, rotation: rotations[index])
        }
        let drawn = placements.map { $0.cardRect.applying($0.transform) }
        let bounds = drawn.dropFirst().reduce(drawn[0]) { $0.union($1) }
        let groupSize = CGSize(width: bounds.width.rounded(.up), height: bounds.height.rounded(.up))

        var width = Int(groupSize.width)
        var height = Int(groupSize.height)
        var origin = CGPoint.zero
        if let backdrop = doc.backdrop {
            let padding = (clamp(backdrop.padding, 0, 1) * maxPaddingFraction * reference).rounded()
            width += 2 * Int(padding)
            height += 2 * Int(padding)
            if let ratio = ratio(of: backdrop.aspect) {
                if Double(width) / Double(height) < ratio {
                    width = Int((Double(height) * ratio).rounded(.up))
                } else {
                    height = Int((Double(width) / ratio).rounded(.up))
                }
            }
            let freeX = Double(width) - groupSize.width
            let freeY = Double(height) - groupSize.height
            origin = CGPoint(
                x: (freeX / 2 * (1 + clamp(backdrop.offsetX, -1, 1))).rounded(),
                y: (freeY / 2 * (1 + clamp(backdrop.offsetY, -1, 1))).rounded())
        }
        let dx = origin.x - bounds.minX
        let dy = origin.y - bounds.minY
        for index in placements.indices {
            placements[index].imageRect = placements[index].imageRect.offsetBy(dx: dx, dy: dy)
            placements[index].cardRect = placements[index].cardRect.offsetBy(dx: dx, dy: dy)
        }
        let size = PixelSize(width: max(width, 1), height: max(height, 1))
        // A screenshot's own size and turn, about its card's center, before its move, so the move holds the card as it
        // is drawn. A screenshot at scale 1 and no turn is skipped, so an edit nobody resized renders as it did.
        for index in placements.indices where doc.images[index].scale != 1 || doc.images[index].rotation != 0 {
            placements[index] = adjusted(
                placements[index], scale: doc.images[index].scale, rotation: doc.images[index].rotation, on: size)
        }
        // A zero offset touches nothing, so an edit nobody moved renders as it did. With a backdrop, a move is a
        // share of this canvas and the frame then grows so the padding around every card stays equal (issue #57).
        // With no backdrop the canvas keeps its size and the card is held inside it.
        let moved = doc.images.contains { $0.offset != .zero }
        if moved, let backdrop = doc.backdrop {
            for index in placements.indices where doc.images[index].offset != .zero {
                let dx = CGFloat((doc.images[index].offset.x * Double(size.width)).rounded())
                let dy = CGFloat((doc.images[index].offset.y * Double(size.height)).rounded())
                placements[index].imageRect = placements[index].imageRect.offsetBy(dx: dx, dy: dy)
                placements[index].cardRect = placements[index].cardRect.offsetBy(dx: dx, dy: dy)
            }
            let framed = equalPadding(placements, backdrop: backdrop, reference: reference)
            return Composition(size: framed.size, placements: framed.placements, group: framed.group)
        }
        for index in placements.indices where doc.images[index].offset != .zero {
            let move = shift(doc.images[index].offset, of: placements[index], on: size)
            placements[index].imageRect = placements[index].imageRect.offsetBy(dx: move.width, dy: move.height)
            placements[index].cardRect = placements[index].cardRect.offsetBy(dx: move.width, dy: move.height)
        }
        return Composition(size: size, placements: placements, group: CGRect(origin: origin, size: groupSize))
    }

    /// `doc` drawn in the canvas the drag started on. Offsets and the backdrop shift move the cards; the size stays.
    private static func composition(holding hold: CompositionHold, doc: ShotDocument) -> Composition {
        var basis = doc
        basis.backdrop?.offsetX = hold.backdropOffsetX
        basis.backdrop?.offsetY = hold.backdropOffsetY
        for (id, offset) in hold.offsets {
            basis.updateImage(id) { $0.offset = offset }
        }
        var composed = composition(for: basis)
        let width = Double(hold.size.width)
        let height = Double(hold.size.height)
        for index in composed.placements.indices {
            let id = composed.placements[index].imageID
            let from = hold.offsets[id] ?? .zero
            let now = doc.images.first { $0.id == id }?.offset ?? from
            let dx = CGFloat(((now.x - from.x) * width).rounded())
            let dy = CGFloat(((now.y - from.y) * height).rounded())
            composed.placements[index].imageRect = composed.placements[index].imageRect.offsetBy(dx: dx, dy: dy)
            composed.placements[index].cardRect = composed.placements[index].cardRect.offsetBy(dx: dx, dy: dy)
        }
        if let backdrop = doc.backdrop {
            let freeX = width - composed.group.width
            let freeY = height - composed.group.height
            let dx = CGFloat((freeX / 2 * (backdrop.offsetX - hold.backdropOffsetX)).rounded())
            let dy = CGFloat((freeY / 2 * (backdrop.offsetY - hold.backdropOffsetY)).rounded())
            if dx != 0 || dy != 0 {
                for index in composed.placements.indices {
                    composed.placements[index].imageRect = composed.placements[index].imageRect.offsetBy(
                        dx: dx, dy: dy)
                    composed.placements[index].cardRect = composed.placements[index].cardRect.offsetBy(
                        dx: dx, dy: dy)
                }
            }
        }
        return Composition(size: hold.size, placements: composed.placements, group: composed.group)
    }

    /// The canvas around `placements` after a move: the same padding on every side of the cards' bounds, then the
    /// aspect, with the bounds centered. A move changes where the cards sit relative to each other, not which side
    /// of the backdrop is thin.
    private static func equalPadding(
        _ placements: [Placement], backdrop: Backdrop, reference: Double
    ) -> (placements: [Placement], size: PixelSize, group: CGRect) {
        let drawn = placements.map { $0.cardRect.applying($0.transform) }
        let bounds = drawn.dropFirst().reduce(drawn[0]) { $0.union($1) }
        let padding = (clamp(backdrop.padding, 0, 1) * maxPaddingFraction * reference).rounded()
        var width = max(Int(bounds.width.rounded(.up)) + 2 * Int(padding), 1)
        var height = max(Int(bounds.height.rounded(.up)) + 2 * Int(padding), 1)
        if let ratio = ratio(of: backdrop.aspect) {
            if Double(width) / Double(height) < ratio {
                width = Int((Double(height) * ratio).rounded(.up))
            } else {
                height = Int((Double(width) / ratio).rounded(.up))
            }
        }
        let freeX = Double(width) - bounds.width
        let freeY = Double(height) - bounds.height
        let origin = CGPoint(x: (freeX / 2).rounded(), y: (freeY / 2).rounded())
        let dx = origin.x - bounds.minX
        let dy = origin.y - bounds.minY
        let moved = placements.map { placement -> Placement in
            var copy = placement
            copy.imageRect = placement.imageRect.offsetBy(dx: dx, dy: dy)
            copy.cardRect = placement.cardRect.offsetBy(dx: dx, dy: dy)
            return copy
        }
        let group = CGRect(
            x: origin.x, y: origin.y, width: bounds.width.rounded(.up), height: bounds.height.rounded(.up))
        return (moved, PixelSize(width: width, height: height), group)
    }

    static func shift(_ offset: ImageOffset, of placement: Placement, on canvas: PixelSize) -> CGSize {
        let drawn = placement.cardRect.applying(placement.transform)
        func held(_ share: Double, span: Int, low: CGFloat, high: CGFloat) -> CGFloat {
            min(max(CGFloat((share * Double(span)).rounded()), min(-low, 0)), max(CGFloat(span) - high, 0))
        }
        return CGSize(
            width: held(offset.x, span: canvas.width, low: drawn.minX, high: drawn.maxX),
            height: held(offset.y, span: canvas.height, low: drawn.minY, high: drawn.maxY))
    }

    /// `offset` snapped back onto the arrangement when a move ends near the screenshot's own place. The frame grows
    /// to keep the padding equal, so a move is not held back by the canvas edge.
    static func heldOffset(_ offset: ImageOffset, of imageID: UUID, in doc: ShotDocument) -> ImageOffset {
        guard doc.images.count > 1, doc.images.contains(where: { $0.id == imageID }) else { return .zero }
        return ImageOffset(
            x: abs(offset.x) < offsetSnap ? 0 : offset.x, y: abs(offset.y) < offsetSnap ? 0 : offset.y)
    }

    static let offsetSnap = 0.015

    /// A card turned by `rotation` over its arrangement's tilt, then scaled about its center by `scale` as the canvas
    /// lets it have it (`held(_:fitting:on:)`), and slid back onto the canvas where it would run past an edge.
    static func adjusted(_ placement: Placement, scale: Double, rotation: Double, on canvas: PixelSize) -> Placement {
        var turned = placement
        turned.rotation += rotation
        let factor = CGFloat(held(scale, fitting: turned, on: canvas))
        if factor != 1 {
            let center = CGPoint(x: turned.cardRect.midX, y: turned.cardRect.midY)
            func scaled(_ rect: CGRect) -> CGRect {
                CGRect(
                    x: center.x + (rect.minX - center.x) * factor, y: center.y + (rect.minY - center.y) * factor,
                    width: rect.width * factor, height: rect.height * factor)
            }
            turned.imageRect = scaled(turned.imageRect)
            turned.cardRect = scaled(turned.cardRect)
        }
        // A card grown or turned past an edge of the canvas is slid back onto it, so the canvas never cuts it.
        let drawn = turned.cardRect.applying(turned.transform)
        let dx = drawn.minX < 0 ? -drawn.minX : min(CGFloat(canvas.width) - drawn.maxX, 0)
        let dy = drawn.minY < 0 ? -drawn.minY : min(CGFloat(canvas.height) - drawn.maxY, 0)
        turned.imageRect = turned.imageRect.offsetBy(dx: dx, dy: dy)
        turned.cardRect = turned.cardRect.offsetBy(dx: dx, dy: dy)
        return turned
    }

    /// The smallest a screenshot gets against the size its arrangement gives it.
    static let minImageScale = 0.25
    static let scaleSnap = 0.03
    /// How near a quarter turn a turn snaps onto it: 4 degrees.
    static let rotationSnap = 4 * Double.pi / 180

    /// `scale` as the canvas lets a card have it: no smaller than `minImageScale`, and no bigger than the card, as it
    /// is turned, still fits on the canvas. The canvas keeps its size, so a card is never cut by its edge, and in a
    /// tight canvas a turned card gets smaller until it is upright again.
    static func held(_ scale: Double, fitting placement: Placement, on canvas: PixelSize) -> Double {
        let cosine = abs(cos(placement.rotation))
        let sine = abs(sin(placement.rotation))
        let width = Double(placement.cardRect.width)
        let height = Double(placement.cardRect.height)
        let fit = min(
            Double(canvas.width) / max(width * cosine + height * sine, 1),
            Double(canvas.height) / max(width * sine + height * cosine, 1))
        return min(max(scale, minImageScale), fit)
    }

    /// `scale` as the canvas lets the screenshot have it, snapped onto 1 near it, so a resize stores the size the
    /// screenshot is drawn at and the next one starts there.
    static func heldScale(_ scale: Double, of imageID: UUID, in doc: ShotDocument) -> Double {
        guard doc.images.count > 1, let image = doc.images.first(where: { $0.id == imageID }) else { return 1 }
        var arranged = doc
        arranged.updateImage(imageID) {
            $0.scale = 1
            $0.rotation = 0
        }
        let canvas = composition(for: arranged)
        guard var placement = canvas.placement(of: imageID) else { return 1 }
        placement.rotation += image.rotation
        return held(abs(scale - 1) < scaleSnap ? 1 : scale, fitting: placement, on: canvas.size)
    }

    /// A turn kept within a half turn either way, and snapped onto a quarter turn within `rotationSnap` of it.
    static func snappedRotation(_ rotation: Double) -> Double {
        let quarter = Double.pi / 2
        let turned = rotation.remainder(dividingBy: 2 * .pi)
        let nearest = (turned / quarter).rounded()
        guard abs(turned - nearest * quarter) < rotationSnap else { return turned }
        return nearest == 0 ? 0 : nearest * quarter
    }

    /// How much each screenshot is scaled. Matched sizes share the median height in a row, a grid and a cascade, and
    /// the median width in a column. Otherwise each keeps its own pixels.
    static func matchedScales(_ sizes: [PixelSize], arrangement: Arrangement) -> [Double] {
        guard arrangement.matchSizes else { return sizes.map { _ in 1 } }
        switch arrangement.style {
        case .column:
            let width = median(sizes.map { Double($0.width) })
            return sizes.map { width / Double(max($0.width, 1)) }
        case .row, .grid, .cascade:
            let height = median(sizes.map { Double($0.height) })
            return sizes.map { height / Double(max($0.height, 1)) }
        }
    }

    private static func arranged(_ cards: [CGSize], arrangement: Arrangement, gap: Double) -> (
        origins: [CGPoint], rotations: [Double]
    ) {
        func aligned(_ length: Double, in span: Double) -> Double {
            switch arrangement.align {
            case .start: 0
            case .center: (span - length) / 2
            case .end: span - length
            }
        }
        let widths = cards.map { Double($0.width) }
        let heights = cards.map { Double($0.height) }
        let tallest = heights.max() ?? 0
        let widest = widths.max() ?? 0
        let flat = cards.map { _ in 0.0 }
        switch arrangement.style {
        case .row:
            var x = 0.0
            let origins = cards.indices.map { index -> CGPoint in
                defer { x += widths[index] + gap }
                return CGPoint(x: x, y: aligned(heights[index], in: tallest))
            }
            return (origins, flat)
        case .column:
            var y = 0.0
            let origins = cards.indices.map { index -> CGPoint in
                defer { y += heights[index] + gap }
                return CGPoint(x: aligned(widths[index], in: widest), y: y)
            }
            return (origins, flat)
        case .grid:
            let columns = Int(Double(cards.count).squareRoot().rounded(.up))
            let origins = cards.indices.map { index -> CGPoint in
                let column = Double(index % columns)
                let row = Double(index / columns)
                return CGPoint(
                    x: column * (widest + gap) + aligned(widths[index], in: widest),
                    y: row * (tallest + gap) + aligned(heights[index], in: tallest))
            }
            return (origins, flat)
        case .cascade:
            var x = 0.0
            let origins = cards.indices.map { index -> CGPoint in
                defer { x += widths[index] * (1 - cascadeOverlap) + gap }
                return CGPoint(x: x, y: aligned(heights[index], in: tallest))
            }
            let rotations = cards.indices.map { $0.isMultiple(of: 2) ? -cascadeTilt : cascadeTilt }
            return (origins, rotations)
        }
    }

    static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }

    /// A backdrop offset after dragging the screenshot by `delta` canvas pixels along an axis with `free` pixels
    /// of room. The offset spans -1...1 across the room, snaps to the center near it, and stays 0 with no room.
    static func movedOffset(from start: Double, by delta: Double, free: Double) -> Double {
        guard free > 0 else { return 0 }
        let moved = clamp(start + delta / (free / 2), -1, 1)
        return abs(moved) < centerSnap ? 0 : moved
    }

    static let centerSnap = 0.04

    static func effectiveCrop(_ image: ShotImage) -> PixelRect {
        let full = PixelRect(image.orientedSize)
        let clipped = image.crop.cgRect.intersection(full.cgRect)
        guard !clipped.isNull, clipped.width >= 1, clipped.height >= 1 else { return full }
        return PixelRect(
            x: Int(clipped.minX), y: Int(clipped.minY), width: Int(clipped.width), height: Int(clipped.height))
    }

    static func ratio(of aspect: Aspect) -> Double? {
        switch aspect {
        case .auto: nil
        case .square: 1
        case .portrait4x5: 4.0 / 5.0
        case .story9x16: 9.0 / 16.0
        case .wide16x9: 16.0 / 9.0
        }
    }

    static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(max(value, low), high)
    }
}
