import CoreGraphics

enum Layout {
    static let maxPaddingFraction = 0.3
    /// The widest inset margin, as a share of the crop's short side.
    static let insetFraction = 0.12

    /// Output canvas in pixels, where the cropped screenshot lands on it, and the card around it (origin top-left).
    /// `imageRect` is always the screenshot's own pixels. The card is the screenshot plus the inset margin on every
    /// side, and the padding is the space around the card. With no inset the card is the image rect.
    static func canvas(for doc: ShotDocument) -> (size: PixelSize, imageRect: CGRect, cardRect: CGRect) {
        canvas(for: doc.images[0], backdrop: doc.backdrop)
    }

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
