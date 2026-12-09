import CoreGraphics
import Foundation

/// Remembers, for each screenshot of the edit, the last turned picture and the last turned, cropped and redacted shot,
/// and the last blurred photo or wallpaper layer, so a render that changes only the backdrop or the preview size does not burn the full-size
/// pixels in again, a scan or a drawn box does not turn them again, and a shadow or corner step does not blur the
/// backdrop again. It also remembers the edge color of each burned-in shot and the small copy of the photo or
/// wallpaper that a blur starts from, so an inset or padding step reads neither full-size picture again. One editor
/// owns one cache and passes it to every render, so the images are freed with the editor. Safe to call from any
/// thread.
final class RenderCache: @unchecked Sendable {
    /// The most pixels of one remembered image: the largest screenshot the app opens (36 MP, about 144 MB). A
    /// larger shot, such as a stitched capture, is made again on every use, so no huge image is held between renders.
    static let maxPixels = 36_000_000

    /// The most pixels of the remembered blurred backdrop layer. The layer is at most `BackdropRenderer.blurLayerSide`
    /// on a side, so this is a ceiling that holds one such layer and no more.
    static let maxBackdropPixels = 1_100_000

    /// Everything that decides the blurred layer of a photo or wallpaper: which picture, how much blur, and the
    /// canvas it is laid out for (the sigma and the aspect-fill both follow the canvas).
    struct BackdropKey: Equatable {
        let fillID: String
        let blur: Double
        let source: PixelSize
        let canvas: PixelSize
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

    /// Which picture a blur source is the small copy of.
    struct BlurSourceKey: Equatable {
        let fillID: String
        let source: PixelSize
    }

    private let maxPixels: Int
    private let maxBackdropPixels: Int
    private let lock = NSLock()
    /// One burned-in shot and one turned picture for each screenshot of the edit.
    private var entries: [UUID: (key: Key, image: CGImage, edge: CGColor?)] = [:]
    private var turned: [UUID: (key: TurnKey, image: CGImage)] = [:]
    private var backdrop: (key: BackdropKey, image: CGImage)?
    private var keptBlurSource: (key: BlurSourceKey, image: CGImage)?
    private var burnCount = 0
    private var turnCount = 0
    private var blurCount = 0
    private var blurSourceCount = 0
    private var edgeCount = 0

    init(maxPixels: Int = RenderCache.maxPixels, maxBackdropPixels: Int = RenderCache.maxBackdropPixels) {
        self.maxPixels = maxPixels
        self.maxBackdropPixels = maxBackdropPixels
    }

    /// How many times the pixels were burned in. Tests hold a budget against it.
    var burns: Int { lock.withLock { burnCount } }

    /// How many times the source was turned. Tests hold a budget against it.
    var turns: Int { lock.withLock { turnCount } }

    /// How many times a backdrop layer was blurred. Tests hold a budget against it.
    var backdropBlurs: Int { lock.withLock { blurCount } }

    /// How many times a photo or wallpaper was drawn down to its blur source. Tests hold a budget against it.
    var blurSources: Int { lock.withLock { blurSourceCount } }

    /// How many times the edge color of a shot was read from its pixels. Tests hold a budget against it.
    var edgeSamples: Int { lock.withLock { edgeCount } }

    /// The small copy of a photo or wallpaper that its blurred layer is drawn from: the remembered one for the same
    /// picture, else the result of `make`. One is kept, at most `BackdropRenderer.blurSourcePixels`.
    func blurSource(for key: BlurSourceKey, make: () throws -> CGImage) rethrows -> CGImage {
        let hit = lock.withLock { keptBlurSource?.key == key ? keptBlurSource?.image : nil }
        if let hit { return hit }
        let image = try make()
        lock.withLock {
            blurSourceCount += 1
            keptBlurSource =
                image.width * image.height <= BackdropRenderer.blurSourcePixels ? (key: key, image: image) : nil
        }
        return image
    }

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

    /// The blurred layer for `key`: the remembered one when the picture, the blur and the canvas are the same, else
    /// the result of `blur`. One layer is kept, and none when it is over the pixel cap.
    func blurredBackdrop(for key: BackdropKey, blur: () throws -> CGImage) rethrows -> CGImage {
        let hit = lock.withLock { backdrop?.key == key ? backdrop?.image : nil }
        if let hit { return hit }
        let image = try blur()
        lock.withLock {
            blurCount += 1
            backdrop = image.width * image.height <= maxBackdropPixels ? (key: key, image: image) : nil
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
    /// pixels has changed, else the result of `burn`.
    func image(for image: ShotImage, crop: PixelRect, burn: () throws -> CGImage) rethrows -> CGImage {
        let key = Key(
            source: image.source, quarters: Orientation.normalized(image.quarters), crop: crop,
            redactions: image.redactions)
        let hit = lock.withLock { entries[image.id]?.key == key ? entries[image.id]?.image : nil }
        if let hit { return hit }
        let burned = try burn()
        lock.withLock {
            burnCount += 1
            entries[image.id] = burned.width * burned.height <= maxPixels ? (key: key, image: burned, edge: nil) : nil
        }
        return burned
    }

    /// Forgets every remembered picture. The share extension calls it before it encodes a PNG, to give the memory back.
    func removeAll() {
        lock.withLock {
            entries = [:]
            turned = [:]
            backdrop = nil
            keptBlurSource = nil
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
