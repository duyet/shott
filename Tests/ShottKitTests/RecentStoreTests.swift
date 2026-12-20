import CoreGraphics
import Foundation
import ImageIO
import Synchronization
import Testing
@testable import Shott

struct RecentStoreTests {
    private final class TickClock: Sendable {
        private let tick = Mutex(0)
        func next() -> Date {
            Date(
                timeIntervalSince1970: 1_000_000
                    + Double(
                        tick.withLock {
                            $0 += 1; return $0
                        }))
        }
    }

    private func sourceFile(_ doc: ShotDocument) -> String { "source-\(doc.images[0].id.uuidString).png" }

    private func makeStore() -> (store: RecentStore, directory: URL) {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-recents-\(UUID().uuidString)", directoryHint: .isDirectory)
        let clock = TickClock()
        return (RecentStore(directory: directory, now: { clock.next() }), directory)
    }

    private func edited() -> ShotDocument {
        var doc = RenderFixture.document(
            width: 100, height: 200, backdrop: Backdrop(padding: 0.2, fill: .solid(RGBA(0.1, 0.2, 0.3))))
        doc.activeImage.crop = PixelRect(x: 10, y: 20, width: 60, height: 120)
        doc.activeImage.redactions = [
            Redaction(rect: PixelRect(x: 12, y: 30, width: 20, height: 10), style: .pixelate),
            Redaction(
                rect: PixelRect(x: 15, y: 60, width: 30, height: 10), style: .blur,
                target: .text(boxes: [PixelRect(x: 15, y: 60, width: 12, height: 10)])),
        ]
        return doc
    }

    @Test func saveListLoadRoundTrips() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let doc = edited()

        let saved = try await store.save(doc, id: nil)
        let listed = await store.list()
        #expect(listed == [saved])
        #expect(saved.pixelSize == Layout.composition(for: doc).size)

        let loaded = try await store.load(saved.id)
        #expect(loaded.state == doc.state)
        #expect(loaded.activeImage.source.pixelSize == doc.activeImage.source.pixelSize)

        let thumb = try Data(contentsOf: store.thumbnailURL(saved.id))
        #expect(Array(thumb.prefix(2)) == [0xFF, 0xD8])
        let image = try #require(
            CGImageSourceCreateWithData(thumb as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
        #expect(max(image.width, image.height) <= RecentStore.thumbnailMaxPixel)
    }

    /// The share extension saves in one process and the app lists in another, each with its own store on the App
    /// Group's folder. What one wrote, the other lists and opens.
    @Test func anotherStoreOnTheSameFolderListsAndOpensASavedEdit() async throws {
        let (extensionStore, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let appStore = RecentStore(directory: directory)
        let doc = edited()

        let saved = try await extensionStore.save(doc, id: nil)

        #expect(await appStore.list() == [saved])
        #expect(try await appStore.load(saved.id).state == doc.state)
    }

    /// Home is often already on screen when the share extension or the shortcut saves. It only hears about that edit
    /// through this note.
    @Test func savingTellsTheAppARecentChanged() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let noted = Mutex(false)
        let token = NotificationCenter.default.addObserver(
            forName: RecentStore.didChange, object: nil, queue: nil
        ) { _ in
            noted.withLock { $0 = true }
        }
        defer { NotificationCenter.default.removeObserver(token) }
        _ = try await store.save(edited(), id: nil)
        for _ in 0..<100 where !noted.withLock({ $0 }) {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(noted.withLock { $0 })
    }

    @Test func updateKeepsIDAndBumpsUpdatedAt() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let doc = edited()
        let first = try await store.save(doc, id: nil)

        let sentinel = Data("kept".utf8)
        try sentinel.write(to: directory.appending(path: "\(first.id.uuidString)/\(sourceFile(doc))"))
        var changed = doc
        changed.activeImage.crop = PixelRect(doc.activeImage.source.pixelSize)
        let second = try await store.save(changed, id: first.id)

        #expect(second.id == first.id)
        #expect(second.createdAt == first.createdAt)
        #expect(second.updatedAt > first.updatedAt)
        #expect(await store.list().count == 1)
        let source = try Data(contentsOf: directory.appending(path: "\(first.id.uuidString)/\(sourceFile(doc))"))
        #expect(source == sentinel, "the source is written once, not on every save")
    }

    @Test func pruningKeepsTheSixtyNewest() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let doc = RenderFixture.document(width: 20, height: 20)
        var saved: [RecentEdit] = []
        for _ in 0..<(RecentStore.limit + 2) { saved.append(try await store.save(doc, id: nil)) }

        let listed = await store.list()
        #expect(listed.count == RecentStore.limit)
        #expect(listed.map(\.id) == saved.suffix(RecentStore.limit).reversed().map(\.id))
        for pruned in saved.prefix(2) {
            #expect(!FileManager.default.fileExists(atPath: directory.appending(path: pruned.id.uuidString).path))
        }
    }

    /// Sixty lossless sources of up to 36 MP can fill the disk, so Recent also stops at a total size.
    @Test func pruningAlsoStopsAtATotalSize() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-recents-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = TickClock()
        let store = RecentStore(directory: directory, maxBytes: 1, now: { clock.next() })
        let doc = RenderFixture.document(width: 20, height: 20)

        let first = try await store.save(doc, id: nil)
        #expect(await store.list() == [first], "The edit just saved stays, even over the limit")
        let second = try await store.save(doc, id: nil)
        #expect(await store.list() == [second], "The oldest edit goes first")
        #expect(!FileManager.default.fileExists(atPath: directory.appending(path: first.id.uuidString).path))
    }

    @Test func deleteRemovesTheFiles() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let saved = try await store.save(edited(), id: nil)

        try await store.delete(saved.id)

        #expect(await store.list().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: directory.appending(path: saved.id.uuidString).path))
        await #expect(throws: (any Error).self) { try await store.load(saved.id) }
    }

    /// Recent keeps each screenshot as it was before anything was hidden. The privacy page says recent edits never
    /// leave the iPhone, so they must stay out of iCloud and computer backups.
    @Test func recentEditsStayOutOfBackups() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try await store.save(edited(), id: nil)
        let values = try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test func clearingRemovesEveryEditAndItsScreenshot() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try await store.save(edited(), id: nil)
        try await store.save(edited(), id: nil)
        #expect(await store.list().count == 2)

        try await store.deleteAll()
        #expect(await store.list().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
        try await store.deleteAll()
    }

    /// The app lists Recent while the share extension is still writing an edit. The folder has its screenshot and no
    /// document yet. Listing deleted it, and the extension's edit was lost.
    @Test func aSaveInFlightSurvivesAListAndALeftoverIsCleared() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let folder = directory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data([1]).write(to: folder.appending(path: "source.png"))

        #expect(await store.list().isEmpty, "An edit with no document is not listed")
        #expect(FileManager.default.fileExists(atPath: folder.path))

        let later = RecentStore(directory: directory, abandonedAfter: 0)
        #expect(await later.list().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: folder.path), "What a cut-short save left is cleared")
    }

    /// An edit made on a 48 MP photo reopens at 36 MP, or in the share extension at 6 MP. Its boxes are pixels of the
    /// bigger picture and must follow what they hide.
    @Test func aRecentDecodedSmallerKeepsItsBoxesOnTheSamePixels() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let doc = edited()
        let saved = try await store.save(doc, id: nil)

        let loaded = try await store.load(saved.id, pixelBudget: 5_000)
        let size = loaded.activeImage.source.pixelSize
        #expect(size.width * size.height <= 5_000)
        #expect(size.width < 100)
        Self.expectBoxesFollow(
            doc.activeImage.state, loaded.activeImage.state, from: doc.activeImage.source.pixelSize, to: size)
    }

    @Test func anOldSaveWithoutASourceSizeUsesThePNGSize() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let doc = edited()
        let saved = try await store.save(doc, id: nil)
        let url = directory.appending(path: "\(saved.id.uuidString)/document.json")
        var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(json.removeValue(forKey: "sourceSizes") != nil, "A new save records the sizes")
        try JSONSerialization.data(withJSONObject: json).write(to: url)

        let loaded = try await store.load(saved.id, pixelBudget: 5_000)
        Self.expectBoxesFollow(
            doc.activeImage.state, loaded.activeImage.state, from: doc.activeImage.source.pixelSize,
            to: loaded.activeImage.source.pixelSize)
    }

    @Test func scaledKeepsATurnedEditInItsFrame() {
        let state = ImageState(
            id: UUID(), crop: PixelRect(x: 0, y: 0, width: 200, height: 100),
            redactions: [Redaction(rect: PixelRect(x: 20, y: 10, width: 40, height: 10), style: .blur)],
            quarters: 1)
        // A 100 x 200 source turned once is 200 x 100. Decoded at half size it is 100 x 50.
        let scaled = RecentStore.scaled(
            state, from: PixelSize(width: 100, height: 200), to: PixelSize(width: 50, height: 100))
        #expect(scaled.crop == PixelRect(x: 0, y: 0, width: 100, height: 50))
        #expect(scaled.redactions[0].rect == PixelRect(x: 10, y: 5, width: 20, height: 5))
    }

    @Test func scaledGrowsABoxOutwardAndKeepsTheCropInside() {
        let state = ImageState(
            id: UUID(), crop: PixelRect(x: 3, y: 3, width: 94, height: 94),
            redactions: [Redaction(rect: PixelRect(x: 5, y: 5, width: 7, height: 7), style: .blur)])
        let scaled = RecentStore.scaled(
            state, from: PixelSize(width: 100, height: 100), to: PixelSize(width: 33, height: 33))
        let box = scaled.redactions[0].rect
        #expect(box == PixelRect(x: 1, y: 1, width: 3, height: 3), "1.65 to 3.96 grows to 1 to 4")
        #expect(scaled.crop.x + scaled.crop.width <= 33 && scaled.crop.y + scaled.crop.height <= 33)
    }

    @Test func scaledGrowsWhatATextBoxRemembersAsDrawn() {
        let state = ImageState(
            id: UUID(), crop: PixelRect(x: 0, y: 0, width: 200, height: 200),
            redactions: [
                Redaction(
                    rect: PixelRect(x: 40, y: 40, width: 60, height: 20), style: .blur,
                    target: .text(boxes: [PixelRect(x: 40, y: 40, width: 60, height: 20)]),
                    drawn: PixelRect(x: 30, y: 31, width: 81, height: 41))
            ])
        let scaled = RecentStore.scaled(
            state, from: PixelSize(width: 200, height: 200), to: PixelSize(width: 100, height: 100))
        // 15 to 55.5 grows to 15 to 56, and 15.5 to 36 grows to 15 to 36.
        #expect(scaled.redactions[0].drawn == PixelRect(x: 15, y: 15, width: 41, height: 21))
    }

    @Test func scaledLeavesAnAreaBoxWithoutDrawnAlone() {
        let state = ImageState(
            id: UUID(), crop: PixelRect(x: 0, y: 0, width: 100, height: 100),
            redactions: [Redaction(rect: PixelRect(x: 10, y: 10, width: 20, height: 20), style: .blur)])
        let scaled = RecentStore.scaled(
            state, from: PixelSize(width: 100, height: 100), to: PixelSize(width: 50, height: 50))
        #expect(scaled.redactions[0].drawn == nil)
    }

    private static func expectBoxesFollow(
        _ before: ImageState, _ after: ImageState, from saved: PixelSize, to decoded: PixelSize
    ) {
        let sx = Double(decoded.width) / Double(saved.width)
        let sy = Double(decoded.height) / Double(saved.height)
        #expect(before.redactions.count == after.redactions.count)
        for (old, new) in zip(before.redactions, after.redactions) {
            #expect(Double(new.rect.x) <= Double(old.rect.x) * sx)
            #expect(Double(new.rect.x + new.rect.width) >= Double(old.rect.x + old.rect.width) * sx)
            #expect(Double(new.rect.y) <= Double(old.rect.y) * sy)
            #expect(Double(new.rect.y + new.rect.height) >= Double(old.rect.y + old.rect.height) * sy)
            guard case .text(let oldBoxes) = old.target, case .text(let newBoxes) = new.target else { continue }
            for (a, b) in zip(oldBoxes, newBoxes) {
                #expect(Double(b.x) <= Double(a.x) * sx)
                #expect(Double(b.x + b.width) >= Double(a.x + a.width) * sx)
            }
        }
    }

    /// Adding a required field to a stored type, or opening an edit from a newer build, made every saved edit
    /// undecodable, and the next listing of Home deleted them all.
    @Test func anEditThisVersionCannotReadIsKeptNotDeleted() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let good = try await store.save(edited(), id: nil)
        let badDoc = edited()
        let bad = try await store.save(badDoc, id: nil)
        let folder = directory.appending(path: bad.id.uuidString)
        try Data(#"{"edit":{"future":true}}"#.utf8).write(to: folder.appending(path: "document.json"))

        #expect(await store.list() == [good], "An unreadable edit is not listed")
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "document.json").path))
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: sourceFile(badDoc)).path))
    }

    @Test func aDocumentWithoutItsScreenshotIsRemoved() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let doc = edited()
        let saved = try await store.save(doc, id: nil)
        let folder = directory.appending(path: saved.id.uuidString)
        try FileManager.default.removeItem(at: folder.appending(path: sourceFile(doc)))

        #expect(await store.list().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func aSaveReusesTheBurnedInShot() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = RenderCache()
        let doc = edited()
        let saved = try await store.save(doc, id: nil, cache: cache)
        #expect(cache.burns == 1, "The save burned through the cache")

        _ = try Renderer.render(doc, cache: cache)
        try await store.save(doc, id: saved.id, cache: cache)
        #expect(cache.burns == 1, "An export and a second save reuse the same burn")
    }
}
