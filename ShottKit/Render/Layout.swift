import CoreGraphics
import Foundation

/// Where one screenshot of an edit lands on the canvas, in canvas pixels with a top-left origin.
struct Placement: Equatable, Sendable {
    let imageID: UUID
    /// The screenshot's effective crop, in its turned frame.
    var crop: PixelRect
    /// Where the crop's pixels land, before `rotation`.
    var imageRect: CGRect
    /// The screenshot plus its inset margin, before `rotation`.
    var cardRect: CGRect
    /// Clockwise, in radians, about the card's center. Only a cascade tilts its cards.
    var rotation: Double

    /// Canvas pixels per pixel of the crop.
    var scale: Double { Double(imageRect.width) / Double(max(crop.width, 1)) }

    /// The card as drawn: turned by `rotation` about its center.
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

    /// Where a point of the crop's turned frame is drawn on the canvas.
    func canvasPoint(of imagePoint: CGPoint) -> CGPoint {
        CGPoint(
            x: imageRect.minX + (imagePoint.x - CGFloat(crop.x)) * scale,
            y: imageRect.minY + (imagePoint.y - CGFloat(crop.y)) * scale
        ).applying(transform)
    }

    /// Whether the drawn card covers `canvasPoint`.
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
    /// moved by itself (`ShotImage.offset`) may sit outside it.
    var group: CGRect

    /// The screenshot drawn on top at `canvasPoint`, if any.
    func placement(at canvasPoint: CGPoint) -> Placement? {
        placements.last { $0.contains(canvasPoint) }
    }

    func placement(of imageID: UUID) -> Placement? {
        placements.first { $0.imageID == imageID }
    }
}

enum Layout {
    static let maxPaddingFraction = 0.3
    /// The widest gap between screenshots, as a share of the median screenshot's short side.
    static let gapFraction = 0.25
    /// A cascade's cards overlap by this share of the card before them.
    static let cascadeOverlap = 1.0 / 3.0
    /// A cascade tilts its cards this far, one way then the other.
    static let cascadeTilt = 3.0 * .pi / 180
    /// The widest inset margin, as a share of the crop's short side.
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
    /// `canvas(for:backdrop:)`, so its pixels never change with the arrangement.
    static func composition(for doc: ShotDocument) -> Composition {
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
        // After the arrangement, so the canvas keeps its size and the other screenshots their places. A zero offset
        // touches nothing, so an edit nobody moved renders as it did.
        for index in placements.indices where doc.images[index].offset != .zero {
            let move = shift(doc.images[index].offset, of: placements[index], on: size)
            placements[index].imageRect = placements[index].imageRect.offsetBy(dx: move.width, dy: move.height)
            placements[index].cardRect = placements[index].cardRect.offsetBy(dx: move.width, dy: move.height)
        }
        return Composition(size: size, placements: placements, group: CGRect(origin: origin, size: groupSize))
    }

    /// A screenshot's own move in whole canvas pixels, held so its card as drawn stays on the canvas.
    static func shift(_ offset: ImageOffset, of placement: Placement, on canvas: PixelSize) -> CGSize {
        let drawn = placement.cardRect.applying(placement.transform)
        func held(_ share: Double, span: Int, low: CGFloat, high: CGFloat) -> CGFloat {
            min(max(CGFloat((share * Double(span)).rounded()), min(-low, 0)), max(CGFloat(span) - high, 0))
        }
        return CGSize(
            width: held(offset.x, span: canvas.width, low: drawn.minX, high: drawn.maxX),
            height: held(offset.y, span: canvas.height, low: drawn.minY, high: drawn.maxY))
    }

    /// `offset` as the canvas lets the screenshot have it: the part its edges hold back is taken off, so the next
    /// drag starts where the screenshot is, and a move that ends near the screenshot's own place snaps onto it.
    static func heldOffset(_ offset: ImageOffset, of imageID: UUID, in doc: ShotDocument) -> ImageOffset {
        guard doc.images.count > 1 else { return .zero }
        var moved = doc
        var still = doc
        let snapped = ImageOffset(
            x: abs(offset.x) < offsetSnap ? 0 : offset.x, y: abs(offset.y) < offsetSnap ? 0 : offset.y)
        moved.updateImage(imageID) { $0.offset = snapped }
        still.updateImage(imageID) { $0.offset = .zero }
        let canvas = composition(for: moved)
        guard let to = canvas.placement(of: imageID), let from = composition(for: still).placement(of: imageID)
        else { return .zero }
        return ImageOffset(
            x: Double(to.cardRect.minX - from.cardRect.minX) / Double(canvas.size.width),
            y: Double(to.cardRect.minY - from.cardRect.minY) / Double(canvas.size.height))
    }

    /// A screenshot dragged to within this share of the canvas of its own place, along an axis, goes back onto it.
    static let offsetSnap = 0.015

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

    /// The top-left of each card, before the group is moved onto the canvas, and its tilt.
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

    /// The crop clamped to the source bounds; an empty or out-of-bounds crop falls back to the full image.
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
