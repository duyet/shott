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

    private func makeStore() -> (store: RecentStore, directory: URL) {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-recents-\(UUID().uuidString)", directoryHint: .isDirectory)
        let clock = TickClock()
        return (RecentStore(directory: directory, now: { clock.next() }), directory)
    }

    private func edited() -> ShotDocument {
        var doc = RenderFixture.document(
            width: 100, height: 200, backdrop: Backdrop(padding: 0.2, fill: .solid(RGBA(0.1, 0.2, 0.3))))
        doc.crop = PixelRect(x: 10, y: 20, width: 60, height: 120)
        doc.redactions = [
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
        #expect(saved.pixelSize == Layout.canvas(for: doc).size)

        let loaded = try await store.load(saved.id)
        #expect(loaded.state == doc.state)
        #expect(loaded.source.pixelSize == doc.source.pixelSize)

        let thumb = try Data(contentsOf: store.thumbnailURL(saved.id))
        #expect(Array(thumb.prefix(2)) == [0xFF, 0xD8])
        let image = try #require(
            CGImageSourceCreateWithData(thumb as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
        #expect(max(image.width, image.height) <= RecentStore.thumbnailMaxPixel)
    }

    @Test func updateKeepsIDAndBumpsUpdatedAt() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let doc = edited()
        let first = try await store.save(doc, id: nil)

        let sentinel = Data("kept".utf8)
        try sentinel.write(to: directory.appending(path: "\(first.id.uuidString)/source.png"))
        var changed = doc
        changed.crop = PixelRect(doc.source.pixelSize)
        let second = try await store.save(changed, id: first.id)

        #expect(second.id == first.id)
        #expect(second.createdAt == first.createdAt)
        #expect(second.updatedAt > first.updatedAt)
        #expect(await store.list().count == 1)
        let source = try Data(contentsOf: directory.appending(path: "\(first.id.uuidString)/source.png"))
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

    /// Settings can clear Recent. Every edit goes, with the unhidden screenshot it kept.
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

    /// Adding a required field to a stored type, or opening an edit from a newer build, made every saved edit
    /// undecodable, and the next listing of Home deleted them all.
    @Test func anEditThisVersionCannotReadIsKeptNotDeleted() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let good = try await store.save(edited(), id: nil)
        let bad = try await store.save(edited(), id: nil)
        let folder = directory.appending(path: bad.id.uuidString)
        try Data(#"{"edit":{"future":true}}"#.utf8).write(to: folder.appending(path: "document.json"))

        #expect(await store.list() == [good], "An unreadable edit is not listed")
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "document.json").path))
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "source.png").path))
    }

    @Test func aDocumentWithoutItsScreenshotIsRemoved() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let saved = try await store.save(edited(), id: nil)
        let folder = directory.appending(path: saved.id.uuidString)
        try FileManager.default.removeItem(at: folder.appending(path: "source.png"))

        #expect(await store.list().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    /// Copy burns the shot in for the export, and the thumbnail of the save needs the same burn.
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
