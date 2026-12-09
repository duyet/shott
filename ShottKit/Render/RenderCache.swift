import CoreGraphics
import Foundation

/// Remembers, for each screenshot of the edit, the last turned picture and the last turned, cropped and redacted shot,
/// and the last blurred photos or wallpapers, so a render that changes only the backdrop or the preview size does
/// not burn the full-size pixels in again, a scan or a drawn box does not turn them again, and a padding, shadow or
/// corner step does not blur the backdrop again. A changed box starts from the kept shot, so only the boxes it
/// touches are burned again. It also remembers the edge color of each burned-in shot, so an inset step does not read
/// the full-size shot again. One editor owns one cache and passes it to every render, so the images are freed with
/// the editor. Safe to call from any thread.
final class RenderCache: @unchecked Sendable {
    /// The most pixels of one remembered image: the largest screenshot the app opens (36 MP, about 144 MB). A
    /// larger shot, such as a stitched capture, is made again on every use, so no huge image is held between renders.
    static let maxPixels = 36_000_000

    /// The most pixels of one remembered blurred picture. Its short side is at most `BackdropRenderer.blurLayerSide`
    /// and a stored photo's long side is at most twice that, so this holds any of them. A heavy blur keeps a
    /// quarter or a sixteenth of it.
    static let maxBackdropPixels = 2_200_000

    /// How many blurred pictures are kept: two in the app, so a drag across a blur step and back blurs once each
    /// way, and one in the share extension, which has little memory.
    static var keptBackdrops: Int { SharedContainer.isExtension ? 1 : 2 }

    /// Everything that decides the blurred picture of a photo or wallpaper: which picture, and the blur as a step of
    /// its short side (`BackdropRenderer.blurStep`). The canvas size is not part of it.
    struct BackdropKey: Equatable {
        let fillID: String
        let source: PixelSize
        let step: Int
    }

    /// A burned-in shot kept from an earlier render of the same picture, turn and crop, and the boxes it holds, as
    /// the document had them.
    struct KeptBurn {
        let image: CGImage
        let redactions: [Redaction]
    }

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
    private let maxBackdropPixels: Int
    private let keptBackdrops: Int
    private let lock = NSLock()
    /// One burned-in shot and one turned picture for each screenshot of the edit.
    private var entries: [UUID: (key: Key, image: CGImage, edge: CGColor?)] = [:]
    private var turned: [UUID: (key: TurnKey, image: CGImage)] = [:]
    /// The blurred pictures, the one used last at the end.
    private var backdrops: [(key: BackdropKey, image: CGImage)] = []
    private var burnCount = 0
    private var partBurnCount = 0
    private var turnCount = 0
    private var blurCount = 0
    private var edgeCount = 0

    init(
        maxPixels: Int = RenderCache.maxPixels, maxBackdropPixels: Int = RenderCache.maxBackdropPixels,
        keptBackdrops: Int = RenderCache.keptBackdrops
    ) {
        self.maxPixels = maxPixels
        self.maxBackdropPixels = maxBackdropPixels
        self.keptBackdrops = keptBackdrops
    }

    /// How many times the pixels were burned in, in whole or in part. Tests hold a budget against it.
    var burns: Int { lock.withLock { burnCount } }

    /// How many of those burns started from a kept shot. Tests hold a budget against it.
    var partBurns: Int { lock.withLock { partBurnCount } }

    /// How many times the source was turned. Tests hold a budget against it.
    var turns: Int { lock.withLock { turnCount } }

    /// How many times a photo or wallpaper was blurred. Tests hold a budget against it.
    var backdropBlurs: Int { lock.withLock { blurCount } }

    /// How many times the edge color of a shot was read from its pixels. Tests hold a budget against it.
    var edgeSamples: Int { lock.withLock { edgeCount } }

    /// The edge color of `image`, a burned-in shot: the remembered one while this cache holds that shot, else the
    /// result of `sample`. It is kept with the shot, so it goes when the shot does.
    func edgeColor(of image: CGImage, sample: () throws -> CGColor) rethrows -> CGColor {
        let hit = lock.withLock { entries.values.first { $0.image === image }?.edge }
        if let hit { return hit }
        let color = try sample()
        lock.withLock {
            edgeCount += 1
            if let id = entries.first(where: { $0.value.image === image })?.key { entries[id]?.edge = color }
        }
        return color
    }

    /// The blurred picture for `key`: a remembered one when the picture and the blur step are the same, else the
    /// result of `blur`. The last `keptBackdrops` are kept, and none that is over the pixel cap.
    func blurredBackdrop(for key: BackdropKey, blur: () throws -> CGImage) rethrows -> CGImage {
        let hit: CGImage? = lock.withLock {
            guard let index = backdrops.firstIndex(where: { $0.key == key }) else { return nil }
            let entry = backdrops.remove(at: index)
            backdrops.append(entry)
            return entry.image
        }
        if let hit { return hit }
        let image = try blur()
        lock.withLock {
            blurCount += 1
            guard image.width * image.height <= maxBackdropPixels else { return }
            backdrops.append((key: key, image: image))
            if backdrops.count > keptBackdrops { backdrops.removeFirst(backdrops.count - keptBackdrops) }
        }
        return image
    }

    /// The source of `image` turned by its quarters: the remembered picture when the source and the turn are the same,
    /// else a new one. Nil when the pixels cannot be read, and then no caller may use the unturned source.
    func orientedImage(of image: ShotImage) -> CGImage? {
        let quarters = Orientation.normalized(image.quarters)
        guard quarters != 0 else { return image.source.cgImage }
        let key = TurnKey(source: image.source, quarters: quarters)
        let hit = lock.withLock { turned[image.id]?.key == key ? turned[image.id]?.image : nil }
        if let hit { return hit }
        guard let turnedImage = Orientation.image(image.source.cgImage, quarters: quarters) else { return nil }
        lock.withLock {
            turnCount += 1
            turned[image.id] =
                turnedImage.width * turnedImage.height <= maxPixels ? (key: key, image: turnedImage) : nil
        }
        return turnedImage
    }

    /// The burned-in shot for `image` and its effective `crop`: the remembered one when nothing that changes its
    /// pixels has changed, else the result of `burn`. When only the boxes changed, `burn` is handed the remembered
    /// shot and its boxes, so it can burn in only what changed. It is handed nil for a new picture, turn or crop.
    func image(for image: ShotImage, crop: PixelRect, burn: (KeptBurn?) throws -> CGImage) rethrows -> CGImage {
        let key = Key(
            source: image.source, quarters: Orientation.normalized(image.quarters), crop: crop,
            redactions: image.redactions)
        let entry = lock.withLock { entries[image.id] }
        if let entry, entry.key == key { return entry.image }
        var kept: KeptBurn?
        if let entry, entry.key.source == key.source, entry.key.quarters == key.quarters, entry.key.crop == key.crop {
            kept = KeptBurn(image: entry.image, redactions: entry.key.redactions)
        }
        let burned = try burn(kept)
        lock.withLock {
            burnCount += 1
            if kept != nil { partBurnCount += 1 }
            entries[image.id] = burned.width * burned.height <= maxPixels ? (key: key, image: burned, edge: nil) : nil
        }
        return burned
    }

    /// Forgets every remembered picture. The share extension calls it before it encodes a PNG, to give the memory back.
    func removeAll() {
        lock.withLock {
            entries = [:]
            turned = [:]
            backdrops = []
        }
    }

    /// Forgets the pictures of screenshots that are no longer in the edit.
    func keep(_ imageIDs: Set<UUID>) {
        lock.withLock {
            entries = entries.filter { imageIDs.contains($0.key) }
            turned = turned.filter { imageIDs.contains($0.key) }
        }
    }
}
