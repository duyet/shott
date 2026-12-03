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
    static let thumbnailMaxPixel = 600

    private struct StoredDocument: Codable {
        var edit: RecentEdit
        var state: DocumentState
    }

    private let directory: URL
    private let photos: PhotoBackdropStore
    private let now: @Sendable () -> Date
    /// A folder with no document yet is a save in flight, here or in the other process: the app lists Recent while
    /// the share extension saves. It is left alone for this long. After that it is what a save cut short left.
    private let abandonedAfter: TimeInterval

    init(
        directory: URL, photos: PhotoBackdropStore = .shared, abandonedAfter: TimeInterval = 600,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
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
        let encoded = try JSONEncoder().encode(StoredDocument(edit: edit, state: doc.state))
        try encoded.write(to: folder.appending(path: "document.json"), options: .atomic)

        for stale in scan().dropFirst(Self.limit) {
            try? FileManager.default.removeItem(at: self.folder(for: stale.id))
        }
        return edit
    }

    func list() async -> [RecentEdit] {
        scan()
    }

    /// `keeping` names backdrop photos that must stay in the photo store when this edit's photo is put back there,
    /// such as the default backdrop's.
    func load(_ id: UUID, keeping: Set<String> = []) async throws -> ShotDocument {
        let folder = folder(for: id)
        let data = try Data(contentsOf: folder.appending(path: "document.json"))
        let stored = try JSONDecoder().decode(StoredDocument.self, from: data)
        let source = try ImageLoader.decode(contentsOf: folder.appending(path: "source.png"))
        if case .photo(let photoID, _)? = stored.state.backdrop?.fill, !photos.hasPhoto(photoID) {
            // The photo may have left the backdrop store since. A missing copy renders the default backdrop.
            try? photos.restore(id: photoID, contentsOf: backdropPhotoURL(photoID, in: folder), keeping: keeping)
        }
        return ShotDocument(source: SourceImage(source), state: stored.state)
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
