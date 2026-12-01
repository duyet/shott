import CoreGraphics

enum Layout {
    /// Canvas size for an image with the same padding on every side.
    static func canvasSize(imageSize: CGSize, padding: CGFloat) -> CGSize {
        CGSize(width: imageSize.width + 2 * padding, height: imageSize.height + 2 * padding)
    }
}
