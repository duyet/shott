import CoreGraphics
import Foundation
import Synchronization

/// The photos a user picked as a backdrop, so they can pick one again later. A document names a photo by id and never
/// holds its pixels, so undo snapshots stay cheap.
///
/// `<id>.jpg` is the photo, downscaled to `maxPixel` on its long side, `<id>-thumb.jpg` is a small copy for tiles and
/// `index.json` lists the ids newest first. Only the last `limit` are kept. The shared store lives in the App Group, so the
/// share extension offers the same photos as the app. Decoded images are cached, two at most, to stay inside the extension's memory budget.
final class PhotoBackdropStore: Sendable {
    static let shared = PhotoBackdropStore(
        directory: SharedContainer.directory.appending(path: "Backdrops", directoryHint: .isDirectory))

    static let limit = 12
    static let maxPixel = 2048
    static let thumbnailMaxPixel = 160
    private static let cacheLimit = 2
    private static let idLength = 36

    /// Decoded photos, least recently used first. The lock also serializes every write to the folder.
    private struct Cache {
        var entries: [(id: String, image: CGImage)] = []

        mutating func hit(_ id: String) -> CGImage? {
            guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
            let entry = entries.remove(at: index)
            entries.append(entry)
            return entry.image
        }

        mutating func remember(_ id: String, _ image: CGImage) {
            entries.removeAll { $0.id == id }
            entries.append((id, image))
            if entries.count > PhotoBackdropStore.cacheLimit { entries.removeFirst() }
        }

        mutating func forget(_ id: String) {
            entries.removeAll { $0.id == id }
        }

        mutating func forget(except ids: Set<String>) {
            entries.removeAll { !ids.contains($0.id) }
        }
    }

    private let directory: URL
    private let cache = Mutex(Cache())

    init(directory: URL) {
        self.directory = directory
    }

    /// Saves a picked photo and returns its id. `keeping` names ids that must survive eviction, such as the one the
    /// default backdrop uses.
    @discardableResult
    func add(_ data: Data, keeping: Set<String> = []) throws -> String {
        let image = try ImageLoader.decode(data, maxPixel: Self.maxPixel)
        let id = UUID().uuidString
        try insert(id: id, jpeg: Exporter.jpegData(image), image: image, keeping: keeping)
        return id
    }

    /// Puts a photo back under its old id, from the copy a Recent edit kept. `keeping` is as in `add`.
    func restore(id: String, contentsOf url: URL, keeping: Set<String> = []) throws {
        guard Self.isValid(id) else { throw ImageLoadError.undecodable }
        let jpeg = try Data(contentsOf: url)
        let image = try ImageLoader.decode(jpeg, maxPixel: Self.maxPixel)
        try insert(id: id, jpeg: jpeg, image: image, keeping: keeping)
    }

    /// Newest first. An id whose file is gone is left out.
    func list() -> [String] {
        readIndex().filter { hasPhoto($0) }
    }

    func hasPhoto(_ id: String) -> Bool {
        Self.isValid(id) && FileManager.default.fileExists(atPath: fileURL(id).path)
    }

    /// The decoded photo, or nil when it is missing or unreadable. Safe to call from any thread.
    func image(id: String) -> CGImage? {
        guard Self.isValid(id) else { return nil }
        if let hit = cache.withLock({ $0.hit(id) }) { return hit }
        guard let image = try? ImageLoader.decode(contentsOf: fileURL(id), maxPixel: Self.maxPixel) else { return nil }
        cache.withLock { $0.remember(id, image) }
        return image
    }

    /// Deletes every picked photo and the index. A document that names one draws the default gradient, like any
    /// missing photo.
    func removeAll() throws {
        try cache.withLock { entries in
            entries.forget(except: [])
            guard FileManager.default.fileExists(atPath: directory.path) else { return }
            try withFolderLock {
                for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
                    try FileManager.default.removeItem(at: url)
                }
            }
        }
    }

    /// Deletes one picked photo, its tile copy and its index entry, under the same folder lock as an add. An id the
    /// store does not hold changes nothing. A document that names it draws the default gradient, like a missing photo.
    func remove(id: String) throws {
        guard Self.isValid(id) else { return }
        try cache.withLock { entries in
            entries.forget(id)
            guard FileManager.default.fileExists(atPath: directory.path) else { return }
            try withFolderLock {
                let manager = FileManager.default
                let ids = readIndex()
                if ids.contains(id) {
                    try JSONEncoder().encode(ids.filter { $0 != id }).write(to: indexURL, options: .atomic)
                }
                for url in [fileURL(id), thumbnailURL(id)] where manager.fileExists(atPath: url.path) {
                    try manager.removeItem(at: url)
                }
            }
        }
    }

    func fileURL(_ id: String) -> URL {
        directory.appending(path: "\(id).jpg")
    }

    func thumbnailURL(_ id: String) -> URL {
        directory.appending(path: "\(id)-thumb.jpg")
    }

    private var indexURL: URL { directory.appending(path: "index.json") }

    /// Ids come out of saved documents, so anything but a UUID is refused before it can reach a file path.
    private static func isValid(_ id: String) -> Bool {
        id.count == idLength && UUID(uuidString: id) != nil
    }

    private func readIndex() -> [String] {
        guard let data = try? Data(contentsOf: indexURL) else { return [] }
        return ((try? JSONDecoder().decode([String].self, from: data)) ?? []).filter(Self.isValid)
    }

    private func insert(id: String, jpeg: Data, image: CGImage, keeping: Set<String>) throws {
        let thumbnail = try Exporter.jpegData(Self.thumbnail(of: image))
        try cache.withLock { entries in
            let listed = try writeLocked(id: id, jpeg: jpeg, thumbnail: thumbnail, keeping: keeping)
            entries.forget(except: listed.subtracting([id]))
            entries.remember(id, image)
        }
    }

    /// Writes the photo and the index while holding the folder lock, and returns the ids the index lists.
    private func writeLocked(id: String, jpeg: Data, thumbnail: Data, keeping: Set<String>) throws -> Set<String> {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        try? directory.excludeFromBackup()
        return try withFolderLock {
            try jpeg.write(to: fileURL(id), options: .atomic)
            try thumbnail.write(to: thumbnailURL(id), options: .atomic)

            var ids = readIndex().filter { $0 != id }
            ids.insert(id, at: 0)
            for candidate in ids.reversed() where ids.count > Self.limit {
                guard candidate != id, !keeping.contains(candidate) else { continue }
                ids.removeAll { $0 == candidate }
            }
            try JSONEncoder().encode(ids).write(to: indexURL, options: .atomic)

            // Anything the index no longer lists, evicted photos and half-written leftovers alike, goes.
            let listed = Set(ids)
            for url in (try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [] {
                let name = url.lastPathComponent
                guard name != indexURL.lastPathComponent, !listed.contains(String(name.prefix(Self.idLength))) else {
                    continue
                }
                try? manager.removeItem(at: url)
            }
            return listed
        }
    }

    /// The app and the share extension both write the index, and the mutex only holds inside one process. An
    /// advisory lock on the folder holds across both, so one cannot list the photos the other is about to add and
    /// delete its files as leftovers. The folder must exist.
    private func withFolderLock<T>(_ body: () throws -> T) throws -> T {
        let descriptor = open(directory.path, O_RDONLY)
        guard descriptor >= 0 else { throw CocoaError(.fileNoSuchFile) }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { flock(descriptor, LOCK_UN) }
        return try body()
    }

    private static func thumbnail(of image: CGImage) throws -> CGImage {
        let scale = min(1, Double(thumbnailMaxPixel) / Double(max(image.width, image.height)))
        return try Raster.scaled(
            image,
            to: PixelSize(
                width: max(1, Int((Double(image.width) * scale).rounded())),
                height: max(1, Int((Double(image.height) * scale).rounded()))))
    }
}
