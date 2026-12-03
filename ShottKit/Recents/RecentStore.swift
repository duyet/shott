import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct RecentEdit: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var createdAt: Date
    var updatedAt: Date
    /// Size of the rendered result, so a grid can reserve the card's aspect ratio before the thumbnail loads.
    var pixelSize: PixelSize
}

enum RecentStoreError: Error, Equatable {
    case encodingFailed
}

/// One folder per edit under `directory`: `source.png` (written once), `backdrop-<id>.jpg` (a photo backdrop's copy), `document.json` (written last, so a half-saved edit is invalid) and `thumb.jpg`.
actor RecentStore {
    /// In the App Group, so an edit saved in the share extension shows in the app's Home.
    static let shared = RecentStore(
        directory: SharedContainer.directory.appending(path: "Recents", directoryHint: .isDirectory))

    static let limit = 60
    /// Every screenshot is kept as a lossless PNG, up to 36 MP, so sixty edits can fill the disk. Past this many
    /// bytes in all, the oldest edits go.
    static let maxBytes: Int64 = 1_500_000_000
    static let thumbnailMaxPixel = 600

    private struct StoredDocument: Codable {
        var edit: RecentEdit
        var state: DocumentState
        /// The edit's crop and boxes are pixels of a source this size. Edits saved before this was recorded have
        /// none, and `source.png`'s own size stands in for it.
        var sourceSize: PixelSize?
    }

    private let directory: URL
    private let photos: PhotoBackdropStore
    private let now: @Sendable () -> Date
    /// A folder with no document yet is a save in flight, here or in the other process: the app lists Recent while
    /// the share extension saves. It is left alone for this long. After that it is what a save cut short left.
    private let abandonedAfter: TimeInterval
    private let maxBytes: Int64

    init(
        directory: URL, photos: PhotoBackdropStore = .shared, abandonedAfter: TimeInterval = 600,
        maxBytes: Int64 = RecentStore.maxBytes, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.maxBytes = maxBytes
        self.directory = directory
        self.photos = photos
        self.abandonedAfter = abandonedAfter
        self.now = now
    }

    @discardableResult
    func save(_ doc: ShotDocument, id: UUID?, cache: RenderCache? = nil) async throws -> RecentEdit {
        let id = id ?? UUID()
        let folder = folder(for: id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Best effort: where the flag cannot be set, the edit is still worth keeping.
        try? directory.excludeFromBackup()

        let sourceURL = folder.appending(path: "source.png")
        if !FileManager.default.fileExists(atPath: sourceURL.path) {
            try Exporter.pngData(doc.source.cgImage).write(to: sourceURL, options: .atomic)
        }

        keepBackdropPhoto(of: doc, in: folder)

        let rendered = try Renderer.render(doc, maxPixel: Self.thumbnailMaxPixel, photos: photos, cache: cache)
        try Self.jpegData(rendered).write(to: folder.appending(path: "thumb.jpg"), options: .atomic)

        let date = now()
        let edit = RecentEdit(
            id: id,
            createdAt: readDocument(in: folder)?.edit.createdAt ?? date,
            updatedAt: date,
            pixelSize: Renderer.outputSize(canvas: Layout.canvas(for: doc).size)
        )
        let encoded = try JSONEncoder().encode(
            StoredDocument(edit: edit, state: doc.state, sourceSize: doc.source.pixelSize))
        try encoded.write(to: folder.appending(path: "document.json"), options: .atomic)

        trim(keeping: id)
        return edit
    }

    /// Removes the oldest edits past the count limit, then past the size limit. The edit just saved always stays.
    private func trim(keeping id: UUID) {
        let manager = FileManager.default
        let listed = scan()
        for stale in listed.dropFirst(Self.limit) { try? manager.removeItem(at: folder(for: stale.id)) }
        var kept = Array(listed.prefix(Self.limit))
        var sizes = Dictionary(uniqueKeysWithValues: kept.map { ($0.id, bytes(in: folder(for: $0.id))) })
        var total = sizes.values.reduce(0, +)
        while total > maxBytes, let oldest = kept.last, oldest.id != id {
            try? manager.removeItem(at: folder(for: oldest.id))
            total -= sizes.removeValue(forKey: oldest.id) ?? 0
            kept.removeLast()
        }
    }

    private func bytes(in folder: URL) -> Int64 {
        var total: Int64 = 0
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey])
        else { return total }
        for case let url as URL in files {
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        return total
    }

    func list() async -> [RecentEdit] {
        scan()
    }

    /// `keeping` names backdrop photos that must stay in the photo store when this edit's photo is put back there,
    /// such as the default backdrop's. The screenshot is decoded within `pixelBudget` pixels, and the edit's crop and
    /// boxes are scaled to the size that came out.
    func load(
        _ id: UUID, keeping: Set<String> = [], pixelBudget: Int = ImageLoader.maxPixelCount
    ) async throws -> ShotDocument {
        let folder = folder(for: id)
        let data = try Data(contentsOf: folder.appending(path: "document.json"))
        let stored = try JSONDecoder().decode(StoredDocument.self, from: data)
        let sourceURL = folder.appending(path: "source.png")
        let source = try ImageLoader.decode(contentsOf: sourceURL, pixelBudget: pixelBudget)
        // Never guess: boxes scaled from the wrong size would sit beside what they hide.
        let saved = try stored.sourceSize ?? Self.pixelSize(ofImageAt: sourceURL)
        let state = Self.scaled(stored.state, from: saved, to: PixelSize(width: source.width, height: source.height))
        if case .photo(let photoID, _)? = stored.state.backdrop?.fill, !photos.hasPhoto(photoID) {
            // The photo may have left the backdrop store since. A missing copy renders the default backdrop.
            try? photos.restore(id: photoID, contentsOf: backdropPhotoURL(photoID, in: folder), keeping: keeping)
        }
        return ShotDocument(source: SourceImage(source), state: state)
    }

    /// The pixel size in an image file's header, without decoding the pixels.
    private static func pixelSize(ofImageAt url: URL) throws -> PixelSize {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { throw ImageLoadError.undecodable }
        return PixelSize(width: width, height: height)
    }

    /// The edit's geometry for a source decoded at `decoded` pixels when it was made on one of `saved` pixels. Boxes
    /// and word boxes grow outward when rounded, so a box never hides less than it did. The crop rounds to the
    /// nearest pixel and stays inside the picture.
    static func scaled(_ state: DocumentState, from saved: PixelSize, to decoded: PixelSize) -> DocumentState {
        guard saved != decoded, saved.width > 0, saved.height > 0 else { return state }
        // Crop and boxes live in the turned frame, so the ratio is taken there.
        let from = Orientation.size(saved, quarters: state.quarters)
        let to = Orientation.size(decoded, quarters: state.quarters)
        let sx = Double(to.width) / Double(from.width)
        let sy = Double(to.height) / Double(from.height)

        func outward(_ rect: PixelRect) -> PixelRect {
            let x0 = min(max(Int((Double(rect.x) * sx).rounded(.down)), 0), to.width - 1)
            let y0 = min(max(Int((Double(rect.y) * sy).rounded(.down)), 0), to.height - 1)
            let x1 = min(max(Int((Double(rect.x + rect.width) * sx).rounded(.up)), x0 + 1), to.width)
            let y1 = min(max(Int((Double(rect.y + rect.height) * sy).rounded(.up)), y0 + 1), to.height)
            return PixelRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
        }

        var result = state
        let crop = state.crop
        let cx0 = min(max(Int((Double(crop.x) * sx).rounded()), 0), to.width - 1)
        let cy0 = min(max(Int((Double(crop.y) * sy).rounded()), 0), to.height - 1)
        let cx1 = min(max(Int((Double(crop.x + crop.width) * sx).rounded()), cx0 + 1), to.width)
        let cy1 = min(max(Int((Double(crop.y + crop.height) * sy).rounded()), cy0 + 1), to.height)
        result.crop = PixelRect(x: cx0, y: cy0, width: cx1 - cx0, height: cy1 - cy0)
        result.redactions = state.redactions.map { redaction in
            var scaled = redaction
            scaled.rect = outward(redaction.rect)
            if case .text(let boxes) = redaction.target { scaled.target = .text(boxes: boxes.map(outward)) }
            return scaled
        }
        return result
    }

    nonisolated func thumbnailURL(_ id: UUID) -> URL {
        folder(for: id).appending(path: "thumb.jpg")
    }

    func delete(_ id: UUID) async throws {
        let folder = folder(for: id)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    /// Removes every Recent edit, with the screenshot each one keeps.
    func deleteAll() async throws {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        try FileManager.default.removeItem(at: directory)
    }

    private nonisolated func folder(for id: UUID) -> URL {
        directory.appending(path: id.uuidString, directoryHint: .isDirectory)
    }

    private nonisolated func backdropPhotoURL(_ photoID: String, in folder: URL) -> URL {
        folder.appending(path: "backdrop-\(photoID).jpg")
    }

    /// A Recent that uses a photo backdrop keeps its own copy, so it reopens the same after the photo store drops it.
    /// Best effort: without the copy the edit still saves and falls back to the default backdrop.
    private func keepBackdropPhoto(of doc: ShotDocument, in folder: URL) {
        let manager = FileManager.default
        var wanted: (photoID: String, url: URL)?
        if case .photo(let photoID, _)? = doc.backdrop?.fill, photos.hasPhoto(photoID) {
            wanted = (photoID, backdropPhotoURL(photoID, in: folder))
        }
        for url in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        where url.lastPathComponent.hasPrefix("backdrop-") && url != wanted?.url {
            try? manager.removeItem(at: url)
        }
        guard let wanted, !manager.fileExists(atPath: wanted.url.path) else { return }
        try? manager.copyItem(at: photos.fileURL(wanted.photoID), to: wanted.url)
    }

    private func readDocument(in folder: URL) -> StoredDocument? {
        guard let data = try? Data(contentsOf: folder.appending(path: "document.json")) else { return nil }
        return try? JSONDecoder().decode(StoredDocument.self, from: data)
    }

    /// Newest first. A folder is deleted only when nothing could ever show it: a document whose screenshot is gone, or
    /// no document at all and no save in flight. A document this version cannot read is not listed but kept. It may
    /// come from another version of the app, and deleting it would lose the user's edit for good.
    private func scan() -> [RecentEdit] {
        let manager = FileManager.default
        guard let folders = try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        var edits: [RecentEdit] = []
        for folder in folders {
            guard let id = UUID(uuidString: folder.lastPathComponent) else { continue }
            guard manager.fileExists(atPath: folder.appending(path: "document.json").path) else {
                if !isSaving(folder) { try? manager.removeItem(at: folder) }
                continue
            }
            guard let stored = readDocument(in: folder), stored.edit.id == id else { continue }
            if manager.fileExists(atPath: folder.appending(path: "source.png").path) {
                edits.append(stored.edit)
            } else {
                try? manager.removeItem(at: folder)
            }
        }
        return edits.sorted { ($0.updatedAt, $0.id.uuidString) > ($1.updatedAt, $1.id.uuidString) }
    }

    /// The document is written last, so a folder without one that changed a moment ago is being saved right now.
    private func isSaving(_ folder: URL) -> Bool {
        let document = folder.appending(path: "document.json")
        guard !FileManager.default.fileExists(atPath: document.path) else { return false }
        let changed = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        return changed.map { Date().timeIntervalSince($0) < abandonedAfter } ?? false
    }

    /// JPEG has no alpha, so the render is flattened onto white first.
    static func jpegData(_ image: CGImage) throws -> Data {
        guard
            let ctx = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: Raster.srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )
        else { throw RecentStoreError.encodingFailed }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(bounds)
        ctx.draw(image, in: bounds)
        guard let flat = ctx.makeImage() else { throw RecentStoreError.encodingFailed }

        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
        else {
            throw RecentStoreError.encodingFailed
        }
        CGImageDestinationAddImage(destination, flat, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw RecentStoreError.encodingFailed }
        return data as Data
    }
}
