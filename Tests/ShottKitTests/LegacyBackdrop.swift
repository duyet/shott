import CoreGraphics
@testable import Shott

/// The backdrop blur as it was before plan 027, kept in the test target only, so a test can hold the new blur's
/// look and its speed against it in one process. The app has one pipeline: `BackdropRenderer.drawWallpaper`.
enum LegacyBackdrop {
    static let layerSide = 1024.0

    /// The picture drawn into a layer the shape of the canvas, at most `layerSide` on a side, blurred there and
    /// drawn up. The blur's sigma and the part of the picture in the layer both follow the canvas, so every new
    /// canvas blurred again.
    static func drawWallpaper(_ wallpaper: CGImage, blur: Double, in ctx: CGContext, bounds: CGRect) throws {
        let rect = BackdropRenderer.fillRect(of: wallpaper, in: bounds)
        let sigma =
            Layout.clamp(blur, 0, 1) * BackdropRenderer.wallpaperBlurFraction
            * Double(min(bounds.width, bounds.height))
        let scale = min(1, layerSide / max(bounds.width, bounds.height))
        let width = max(1, Int((bounds.width * scale).rounded()))
        let height = max(1, Int((bounds.height * scale).rounded()))
        let sx = Double(width) / bounds.width, sy = Double(height) / bounds.height
        let layer = try Raster.makeContext(width: width, height: height)
        layer.draw(
            wallpaper,
            in: CGRect(x: rect.minX * sx, y: rect.minY * sy, width: rect.width * sx, height: rect.height * sy))
        ctx.draw(Raster.blurred(try Raster.finish(layer), sigma: sigma * scale), in: bounds)
    }
}
