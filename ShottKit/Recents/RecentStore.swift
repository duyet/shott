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

/// One folder per edit under `directory`: `source.png` (written once), `document.json` (written last, so a half-saved edit is invalid) and `thumb.jpg`.
actor RecentStore {
    static let shared = RecentStore(
        directory: URL.applicationSupportDirectory.appending(path: "Recents", directoryHint: .isDirectory))

    static let limit = 60
    static let thumbnailMaxPixel = 600

    private struct StoredDocument: Codable {
        var edit: RecentEdit
        var state: DocumentState
    }

    private let directory: URL
    private let now: @Sendable () -> Date

    init(directory: URL, now: @escaping @Sendable () -> Date = { Date() }) {
        self.directory = directory
        self.now = now
    }

    @discardableResult
    func save(_ doc: ShotDocument, id: UUID?) async throws -> RecentEdit {
        let id = id ?? UUID()
        let folder = folder(for: id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let sourceURL = folder.appending(path: "source.png")
        if !FileManager.default.fileExists(atPath: sourceURL.path) {
            try Exporter.pngData(doc.source.cgImage).write(to: sourceURL, options: .atomic)
        }

        let rendered = try Renderer.render(doc, maxPixel: Self.thumbnailMaxPixel)
        try Self.jpegData(rendered).write(to: folder.appending(path: "thumb.jpg"), options: .atomic)

        let date = now()
        let edit = RecentEdit(
            id: id,
            createdAt: readDocument(in: folder)?.edit.createdAt ?? date,
            updatedAt: date,
            pixelSize: Layout.canvas(for: doc).size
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

    func load(_ id: UUID) async throws -> ShotDocument {
        let folder = folder(for: id)
        let data = try Data(contentsOf: folder.appending(path: "document.json"))
        let stored = try JSONDecoder().decode(StoredDocument.self, from: data)
        let source = try ImageLoader.decode(contentsOf: folder.appending(path: "source.png"))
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

    private nonisolated func folder(for id: UUID) -> URL {
        directory.appending(path: id.uuidString, directoryHint: .isDirectory)
    }

    private func readDocument(in folder: URL) -> StoredDocument? {
        guard let data = try? Data(contentsOf: folder.appending(path: "document.json")) else { return nil }
        return try? JSONDecoder().decode(StoredDocument.self, from: data)
    }

    /// Newest first. A folder whose document or source is unreadable is deleted rather than listed.
    private func scan() -> [RecentEdit] {
        let manager = FileManager.default
        guard let folders = try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        var edits: [RecentEdit] = []
        for folder in folders {
            guard let id = UUID(uuidString: folder.lastPathComponent) else { continue }
            if let stored = readDocument(in: folder), stored.edit.id == id,
                manager.fileExists(atPath: folder.appending(path: "source.png").path)
            {
                edits.append(stored.edit)
            } else {
                try? manager.removeItem(at: folder)
            }
        }
        return edits.sorted { ($0.updatedAt, $0.id.uuidString) > ($1.updatedAt, $1.id.uuidString) }
    }

    /// JPEG has no alpha, so the render is flattened onto white first.
    private static func jpegData(_ image: CGImage) throws -> Data {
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
