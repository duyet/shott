import CoreGraphics
import Foundation

/// Remembers the last turned picture and the last turned, cropped and redacted screenshot, so a render that changes
/// only the backdrop or the preview size does not burn the full-size pixels in again, and a scan or a drawn box does
/// not turn them again. One editor owns one cache and passes it to every render, so the images are freed with the
/// editor. Safe to call from any thread.
final class RenderCache: @unchecked Sendable {
    /// The most pixels of one remembered image: the largest screenshot the app opens (36 MP, about 144 MB). A
    /// larger shot, such as a stitched capture, is made again on every use, so no huge image is held between renders.
    static let maxPixels = 36_000_000

    private struct Key: Equatable {
        let source: SourceImage
        let quarters: Int
        let crop: PixelRect
        let redactions: [Redaction]
    }

    private struct TurnKey: Equatable {
        let source: SourceImage
        let quarters: Int
    }

    private let maxPixels: Int
    private let lock = NSLock()
    private var entry: (key: Key, image: CGImage)?
    private var turned: (key: TurnKey, image: CGImage)?
    private var burnCount = 0
    private var turnCount = 0

    init(maxPixels: Int = RenderCache.maxPixels) { self.maxPixels = maxPixels }

    /// How many times the pixels were burned in. Tests hold a budget against it.
    var burns: Int { lock.withLock { burnCount } }

    /// How many times the source was turned. Tests hold a budget against it.
    var turns: Int { lock.withLock { turnCount } }

    /// The source of `doc` turned by its quarters: the remembered picture when the source and the turn are the same,
    /// else a new one. Nil when the pixels cannot be read, and then no caller may use the unturned source.
    func orientedImage(of doc: ShotDocument) -> CGImage? {
        let quarters = Orientation.normalized(doc.quarters)
        guard quarters != 0 else { return doc.source.cgImage }
        let key = TurnKey(source: doc.source, quarters: quarters)
        let hit = lock.withLock { turned?.key == key ? turned?.image : nil }
        if let hit { return hit }
        guard let image = Orientation.image(doc.source.cgImage, quarters: quarters) else { return nil }
        lock.withLock {
            turnCount += 1
            turned = image.width * image.height <= maxPixels ? (key: key, image: image) : nil
        }
        return image
    }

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
            entry = image.width * image.height <= maxPixels ? (key: key, image: image) : nil
        }
        return image
    }
}
