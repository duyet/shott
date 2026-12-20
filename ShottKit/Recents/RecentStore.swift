import CoreGraphics
import Foundation
import ImageIO
import Synchronization

struct RecentEdit: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var createdAt: Date
    var updatedAt: Date
    var pixelSize: PixelSize
}

/// One folder per edit under `directory`: `source-<image id>.png` for each screenshot (written once; an edit saved
/// before an edit could hold several keeps its one as `source.png`), `backdrop-<id>.jpg` (a photo backdrop's copy), `document.json` (written last, so a half-saved edit is invalid) and `thumb.jpg`.
actor RecentStore {
    /// In the App Group, so an edit saved in the share extension shows in the app's Home.
    static let shared = RecentStore(
        directory: SharedContainer.directory.appending(path: "Recents", directoryHint: .isDirectory))

    static let limit = 60
    /// Posted in this process, and across processes, when a Recent is saved or removed. Home listens and lists again.
    private static let changeIdentifier = "oneni.shott.recents-did-change"
    static let didChange = Notification.Name(changeIdentifier)
    /// `CFString` is not Sendable, so it is made where it is used instead of kept in a static.
    private static var changeName: CFString { changeIdentifier as CFString }
    /// How many notes this process is posting. The Darwin echo of its own note is not delivered twice.
    private static let notingDepth = Mutex(0)
    nonisolated(unsafe) private static var isWatching = false

    /// Tells the app, including one already on screen, that Recent changed. The share extension and the shortcut save
    /// in a moment the app may never leave the foreground, so a scene-phase reload would not see the new edit.
    nonisolated static func noteChange() {
        notingDepth.withLock { $0 += 1 }
        defer { notingDepth.withLock { $0 -= 1 } }
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(rawValue: changeName), nil, nil, true)
        // Home updates its list from this note, so it has to arrive on the main thread. Sync would deadlock when the
        // main actor is already waiting on this store.
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: RecentStore.didChange, object: nil)
        }
    }

    /// The other process's note arrives through Darwin. This process's own note is ignored here: `noteChange` already
    /// posted `didChange`.
    nonisolated static func startWatchingOtherProcesses() {
        guard !isWatching else { return }
        isWatching = true
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, _, _, _ in
                guard RecentStore.notingDepth.withLock({ $0 == 0 }) else { return }
                Task { @MainActor in
                    NotificationCenter.default.post(name: RecentStore.didChange, object: nil)
                }
            }, changeName, nil, .deliverImmediately)
    }

    /// Every screenshot is kept as a lossless PNG, up to 36 MP, so sixty edits can fill the disk. Past this many
    /// bytes in all, the oldest edits go.
    static let maxBytes: Int64 = 1_500_000_000
    static let thumbnailMaxPixel = 600

    private struct StoredDocument: Codable {
        var edit: RecentEdit
        var state: DocumentState
        /// Each screenshot's crop and boxes are pixels of a source this size, in the order of `state.images`. Edits
        /// saved before this was recorded have none, and the stored picture's own size stands in for it.
        var sourceSizes: [PixelSize]

        init(edit: RecentEdit, state: DocumentState, sourceSizes: [PixelSize]) {
            self.edit = edit
            self.state = state
            self.sourceSizes = sourceSizes
        }

        private enum CodingKeys: String, CodingKey { case edit, state, sourceSizes, sourceSize }

        /// An edit saved before an edit could hold several screenshots records one `sourceSize`, or none.
        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            edit = try c.decode(RecentEdit.self, forKey: .edit)
            state = try c.decode(DocumentState.self, forKey: .state)
            if let sizes = try c.decodeIfPresent([PixelSize].self, forKey: .sourceSizes) {
                sourceSizes = sizes
            } else {
                sourceSizes = try c.decodeIfPresent(PixelSize.self, forKey: .sourceSize).map { [$0] } ?? []
            }
        }

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(edit, forKey: .edit)
            try c.encode(state, forKey: .state)
            try c.encode(sourceSizes, forKey: .sourceSizes)
        }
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

        for image in doc.images {
            let url = sourceURL(image.id, in: folder)
            if !FileManager.default.fileExists(atPath: url.path) {
                try Exporter.pngData(image.source.cgImage).write(to: url, options: .atomic)
            }
        }

        keepBackdropPhoto(of: doc, in: folder)
        let previous = readDocument(in: folder)

        let rendered = try Renderer.render(doc, maxPixel: Self.thumbnailMaxPixel, photos: photos, cache: cache)
        try Exporter.jpegData(rendered).write(to: folder.appending(path: "thumb.jpg"), options: .atomic)

        let date = now()
        let edit = RecentEdit(
            id: id,
            createdAt: previous?.edit.createdAt ?? date,
            updatedAt: date,
            pixelSize: Renderer.outputSize(
                canvas: Layout.composition(for: doc).size, budget: Renderer.outputBudget(for: doc))
        )
        let kept = geometry(of: doc, previous: previous, in: folder)
        let encoded = try JSONEncoder().encode(
            StoredDocument(edit: edit, state: kept.state, sourceSizes: kept.sizes))
        try encoded.write(to: folder.appending(path: "document.json"), options: .atomic)
        removeSources(in: folder, keeping: Set(doc.images.map(\.id)))

        trim(keeping: id)
        Self.noteChange()
        return edit
    }

    /// The state and source sizes to store for `doc`. A screenshot decoded smaller than its stored picture (the share
    /// extension opens one at 6 MP) has had its boxes and crop scaled to that size. When it was not edited since, the
    /// stored geometry is kept as it was, so opening and closing in the app and the extension never rounds it again.
    private func geometry(
        of doc: ShotDocument, previous: StoredDocument?, in folder: URL
    ) -> (state: DocumentState, sizes: [PixelSize]) {
        var state = doc.state
        var sizes = doc.images.map(\.source.pixelSize)
        guard let previous else { return (state, sizes) }
        for (index, image) in doc.images.enumerated() {
            guard let old = previous.state.images.firstIndex(where: { $0.id == image.id }) else { continue }
            var oldSize = previous.sourceSizes.indices.contains(old) ? previous.sourceSizes[old] : nil
            if oldSize == nil { oldSize = try? Self.pixelSize(ofImageAt: sourceURL(image.id, in: folder)) }
            guard let oldSize, Self.scaled(previous.state.images[old], from: oldSize, to: sizes[index]) == image.state
            else { continue }
            state.images[index] = previous.state.images[old]
            sizes[index] = oldSize
        }
        return (state, sizes)
    }

    /// A copy of an edit under a new id, made by copying its files, so the copy keeps every source pixel and the
    /// geometry as stored. Decoding and saving it again would re-encode the pixels at the shared budget.
    @discardableResult
    func duplicate(_ id: UUID) async throws -> RecentEdit {
        let source = folder(for: id)
        guard var stored = readDocument(in: source), stored.edit.id == id else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let copyID = UUID()
        let target = folder(for: copyID)
        try FileManager.default.copyItem(at: source, to: target)
        do {
            // The copied document names the old id, so the folder is not listed until the new one replaces it.
            let date = now()
            stored.edit = RecentEdit(id: copyID, createdAt: date, updatedAt: date, pixelSize: stored.edit.pixelSize)
            try JSONEncoder().encode(stored).write(to: target.appending(path: "document.json"), options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
        trim(keeping: copyID)
        Self.noteChange()
        return stored.edit
    }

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

    /// Recent edits, newest first. `maxImages` leaves out edits holding more screenshots than that, for the share
    /// extension, which edits one screenshot and is ended by iOS at about 120 MB.
    func list(maxImages: Int? = nil) async -> [RecentEdit] {
        scanEntries().filter { $0.images <= (maxImages ?? .max) }.map(\.edit)
    }

    /// `keeping` names backdrop photos that must stay in the photo store when this edit's photo is put back there,
    /// such as the default backdrop's. The screenshots share `pixelBudget` (`ImageLoader.pixelBudget(sharing:among:)`),
    /// and each one's crop and boxes are scaled to the size that came out.
    func load(
        _ id: UUID, keeping: Set<String> = [], pixelBudget: Int = ImageLoader.maxPixelCount
    ) async throws -> ShotDocument {
        let folder = folder(for: id)
        let data = try Data(contentsOf: folder.appending(path: "document.json"))
        let stored = try JSONDecoder().decode(StoredDocument.self, from: data)
        var images: [ShotImage] = []
        for (index, state) in stored.state.images.enumerated() {
            let url = sourceURL(state.id, in: folder)
            let source = try ImageLoader.decode(
                contentsOf: url,
                pixelBudget: ImageLoader.pixelBudget(sharing: pixelBudget, among: stored.state.images.count))
            // Never guess: boxes scaled from the wrong size would sit beside what they hide.
            let saved =
                try stored.sourceSizes.indices.contains(index)
                ? stored.sourceSizes[index] : Self.pixelSize(ofImageAt: url)
            let scaled = Self.scaled(state, from: saved, to: PixelSize(width: source.width, height: source.height))
            images.append(ShotImage(source: SourceImage(source), state: scaled))
        }
        if case .photo(let photoID, _)? = stored.state.backdrop?.fill, !photos.hasPhoto(photoID) {
            // The photo may have left the backdrop store since. A missing copy renders the default backdrop.
            try? photos.restore(id: photoID, contentsOf: backdropPhotoURL(photoID, in: folder), keeping: keeping)
        }
        var document = ShotDocument(
            images: images, backdrop: stored.state.backdrop, arrangement: stored.state.arrangement)
        // Missing in an edit saved before the active screenshot was kept, which opens on the first, as it always did.
        if let active = stored.state.activeImageID { document.activate(active) }
        return document
    }

    private static func pixelSize(ofImageAt url: URL) throws -> PixelSize {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
            let size = ImageLoader.pixelSize(of: source)
        else { throw ImageLoadError.undecodable }
        return size
    }

    /// The edit's geometry for a source decoded at `decoded` pixels when it was made on one of `saved` pixels. Boxes
    /// and word boxes grow outward when rounded, so a box never hides less than it did. The crop rounds to the
    /// nearest pixel and stays inside the picture.
    static func scaled(_ state: ImageState, from saved: PixelSize, to decoded: PixelSize) -> ImageState {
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
            scaled.drawn = redaction.drawn.map(outward)
            if case .text(let boxes) = redaction.target { scaled.target = .text(boxes: boxes.map(outward)) }
            return scaled
        }
        result.arrows = state.arrows.map { arrow in
            var scaled = arrow
            scaled.start = PixelPoint(x: arrow.start.x * sx, y: arrow.start.y * sy)
            scaled.control = PixelPoint(x: arrow.control.x * sx, y: arrow.control.y * sy)
            scaled.end = PixelPoint(x: arrow.end.x * sx, y: arrow.end.y * sy)
            return scaled
        }
        result.strokes = state.strokes.map { stroke in
            var scaled = stroke
            scaled.points = stroke.points.map { PixelPoint(x: $0.x * sx, y: $0.y * sy) }
            return scaled
        }
        result.texts = state.texts.map { note in
            var scaled = note
            scaled.center = PixelPoint(x: note.center.x * sx, y: note.center.y * sy)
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
        Self.noteChange()
    }

    func deleteAll() async throws {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        try FileManager.default.removeItem(at: directory)
        Self.noteChange()
    }

    private nonisolated func folder(for id: UUID) -> URL {
        directory.appending(path: id.uuidString, directoryHint: .isDirectory)
    }

    /// Where a screenshot's pixels are kept. The one screenshot of an edit saved before an edit could hold several is
    /// `source.png`.
    private nonisolated func sourceURL(_ imageID: UUID, in folder: URL) -> URL {
        folder.appending(path: imageID == ImageState.legacyID ? "source.png" : "source-\(imageID.uuidString).png")
    }

    private func removeSources(in folder: URL, keeping ids: Set<UUID>) {
        let kept = Set(ids.map { sourceURL($0, in: folder).lastPathComponent })
        for url in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        where url.lastPathComponent.hasPrefix("source") && url.pathExtension == "png"
            && !kept.contains(url.lastPathComponent)
        {
            try? FileManager.default.removeItem(at: url)
        }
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
        scanEntries().map(\.edit)
    }

    private func scanEntries() -> [(edit: RecentEdit, images: Int)] {
        let manager = FileManager.default
        guard let folders = try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        var edits: [(edit: RecentEdit, images: Int)] = []
        for folder in folders {
            guard let id = UUID(uuidString: folder.lastPathComponent) else { continue }
            guard manager.fileExists(atPath: folder.appending(path: "document.json").path) else {
                if !isSaving(folder) { try? manager.removeItem(at: folder) }
                continue
            }
            guard let stored = readDocument(in: folder), stored.edit.id == id else { continue }
            var hasEverySource = true
            for image in stored.state.images where !manager.fileExists(atPath: sourceURL(image.id, in: folder).path) {
                hasEverySource = false
            }
            if hasEverySource {
                edits.append((stored.edit, stored.state.images.count))
            } else {
                try? manager.removeItem(at: folder)
            }
        }
        return edits.sorted { ($0.edit.updatedAt, $0.edit.id.uuidString) > ($1.edit.updatedAt, $1.edit.id.uuidString) }
    }

    private func isSaving(_ folder: URL) -> Bool {
        let document = folder.appending(path: "document.json")
        guard !FileManager.default.fileExists(atPath: document.path) else { return false }
        let changed = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        return changed.map { Date().timeIntervalSince($0) < abandonedAfter } ?? false
    }
}
