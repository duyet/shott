import CoreGraphics

enum CropAspect: String, CaseIterable, Identifiable {
    case free, original, square, portrait4x5, portrait3x4, story9x16, wide16x9

    var id: String { rawValue }

    var title: String {
        switch self {
        case .free: "Free"
        case .original: "Original"
        case .square: "1:1"
        case .portrait4x5: "4:5"
        case .portrait3x4: "3:4"
        case .story9x16: "9:16"
        case .wide16x9: "16:9"
        }
    }

    /// Width over height, or nil when the crop is unconstrained.
    func ratio(for size: PixelSize) -> CGFloat? {
        switch self {
        case .free: nil
        case .original: CGFloat(size.width) / CGFloat(size.height)
        case .square: 1
        case .portrait4x5: 4.0 / 5.0
        case .portrait3x4: 3.0 / 4.0
        case .story9x16: 9.0 / 16.0
        case .wide16x9: 16.0 / 9.0
        }
    }
}

enum CropHandle: CaseIterable, Identifiable {
    case topLeading, topTrailing, bottomLeading, bottomTrailing, move

    var id: Self { self }

    static let corners: [CropHandle] = [.topLeading, .topTrailing, .bottomLeading, .bottomTrailing]

    func point(in rect: CGRect) -> CGPoint {
        switch self {
        case .topLeading: CGPoint(x: rect.minX, y: rect.minY)
        case .topTrailing: CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomLeading: CGPoint(x: rect.minX, y: rect.maxY)
        case .bottomTrailing, .move: CGPoint(x: rect.maxX, y: rect.maxY)
        }
    }
}

/// Crop math in source pixels, kept free of views so it can be tested directly.
enum CropGeometry {
    static let minSide: CGFloat = 64

    static func centeredRect(ratio: CGFloat, in size: PixelSize) -> PixelRect {
        let width = CGFloat(size.width), height = CGFloat(size.height)
        let fitted =
            width / height > ratio
            ? CGSize(width: height * ratio, height: height)
            : CGSize(width: width, height: width / ratio)
        return pixelRect(
            CGRect(
                x: (width - fitted.width) / 2, y: (height - fitted.height) / 2,
                width: fitted.width, height: fitted.height))
    }

    /// The crop after dragging a handle by a translation. A corner drag keeps the opposite corner fixed,
    /// never leaves bounds, and keeps the ratio when one is set.
    static func adjust(
        _ start: CGRect, handle: CropHandle, by translation: CGSize, ratio: CGFloat?, bounds: CGRect,
        minSide: CGFloat = CropGeometry.minSide
    ) -> CGRect {
        let anchor: CGPoint
        let corner: CGPoint
        switch handle {
        case .move:
            let x = min(max(start.minX + translation.width, bounds.minX), bounds.maxX - start.width)
            let y = min(max(start.minY + translation.height, bounds.minY), bounds.maxY - start.height)
            return CGRect(origin: CGPoint(x: x, y: y), size: start.size)
        case .topLeading:
            anchor = CGPoint(x: start.maxX, y: start.maxY); corner = CGPoint(x: start.minX, y: start.minY)
        case .topTrailing:
            anchor = CGPoint(x: start.minX, y: start.maxY); corner = CGPoint(x: start.maxX, y: start.minY)
        case .bottomLeading:
            anchor = CGPoint(x: start.maxX, y: start.minY); corner = CGPoint(x: start.minX, y: start.maxY)
        case .bottomTrailing:
            anchor = CGPoint(x: start.minX, y: start.minY); corner = CGPoint(x: start.maxX, y: start.maxY)
        }
        let towardMinX = corner.x < anchor.x
        let towardMinY = corner.y < anchor.y
        let maxWidth = towardMinX ? anchor.x - bounds.minX : bounds.maxX - anchor.x
        let maxHeight = towardMinY ? anchor.y - bounds.minY : bounds.maxY - anchor.y
        let draggedX = corner.x + translation.width
        let draggedY = corner.y + translation.height
        var width = min(max(towardMinX ? anchor.x - draggedX : draggedX - anchor.x, minSide), maxWidth)
        var height = min(max(towardMinY ? anchor.y - draggedY : draggedY - anchor.y, minSide), maxHeight)
        if let ratio {
            if width / height > ratio { width = height * ratio } else { height = width / ratio }
        }
        return CGRect(
            x: towardMinX ? anchor.x - width : anchor.x,
            y: towardMinY ? anchor.y - height : anchor.y,
            width: width, height: height)
    }

    static func pixelRect(_ rect: CGRect) -> PixelRect {
        PixelRect(
            x: Int(rect.minX.rounded()), y: Int(rect.minY.rounded()),
            width: Int(rect.width.rounded()), height: Int(rect.height.rounded()))
    }
}
