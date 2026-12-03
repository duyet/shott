import CoreGraphics
import Foundation

/// Remembers the last turned, cropped and redacted screenshot, so a render that changes only the backdrop or the
/// preview size does not burn the full-size pixels in again. One editor owns one cache and passes it to every render,
/// so the image is freed with the editor. Safe to call from any thread.
final class RenderCache: @unchecked Sendable {
    /// A larger shot is burned in on every render, as it was before the cache, so no huge image is held between
    /// renders. An iPhone or iPad screenshot is well under this.
    static let maxPixels = 8_000_000

    private struct Key: Equatable {
        let source: SourceImage
        let quarters: Int
        let crop: PixelRect
        let redactions: [Redaction]
    }

    private let lock = NSLock()
    private var entry: (key: Key, image: CGImage)?
    private var burnCount = 0

    /// How many times the pixels were burned in. Tests hold a budget against it.
    var burns: Int { lock.withLock { burnCount } }

    /// The burned-in shot for `doc` and its effective `crop`: the remembered one when nothing that changes its
    /// pixels has changed, else the result of `burn`.
    func image(for doc: ShotDocument, crop: PixelRect, burn: () throws -> CGImage) rethrows -> CGImage {
        let key = Key(
            source: doc.source, quarters: Orientation.normalized(doc.quarters), crop: crop,
            redactions: doc.redactions)
        let hit = lock.withLock { entry?.key == key ? entry?.image : nil }
        if let hit { return hit }
        let image = try burn()
        lock.withLock {
            burnCount += 1
            entry = image.width * image.height <= Self.maxPixels ? (key: key, image: image) : nil
        }
        return image
    }
}
