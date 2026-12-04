import CoreGraphics
import Foundation
import Synchronization
import Testing
@testable import Shott

struct PhotoBackdropStoreTests {
    /// What concurrent adds report back, safe to fill from any thread.
    private final class Tally: Sendable {
        private let state = Mutex((ids: [String](), failures: 0))
        func added(_ id: String) { state.withLock { $0.ids.append(id) } }
        func failed() { state.withLock { $0.failures += 1 } }
        var ids: [String] { state.withLock { $0.ids } }
        var failures: Int { state.withLock { $0.failures } }
    }

    private func makeStore() -> (store: PhotoBackdropStore, directory: URL) {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-backdrops-\(UUID().uuidString)", directoryHint: .isDirectory)
        return (PhotoBackdropStore(directory: directory), directory)
    }

    private func photo(
        width: Int = 300, height: Int = 200, color: (r: UInt8, g: UInt8, b: UInt8) = (0, 0, 255)
    ) throws -> Data {
        try Exporter.pngData(RenderFixture.image(width: width, height: height, color: color))
    }

    private func near(_ pixel: (r: Int, g: Int, b: Int, a: Int), _ color: (r: UInt8, g: UInt8, b: UInt8)) -> Bool {
        abs(pixel.r - Int(color.r)) <= 12 && abs(pixel.g - Int(color.g)) <= 12 && abs(pixel.b - Int(color.b)) <= 12
    }

    @Test func aSavedPhotoComesBackByIDAndSurvivesARelaunch() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let id = try store.add(photo(color: (200, 40, 40)))

        #expect(store.list() == [id])
        let image = try #require(store.image(id: id))
        #expect(image.width == 300 && image.height == 200)
        #expect(near(PixelGrid(image).pixel(150, 100), (200, 40, 40)))
        let thumbnail = try Data(contentsOf: store.thumbnailURL(id))
        #expect(Array(thumbnail.prefix(2)) == [0xFF, 0xD8])

        let relaunched = PhotoBackdropStore(directory: directory)
        #expect(relaunched.list() == [id])
        #expect(relaunched.image(id: id)?.width == 300)
    }

    @Test func aBigPhotoIsDownscaledToTheLongSideLimit() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let id = try store.add(photo(width: 3000, height: 1500))

        let image = try #require(store.image(id: id))
        #expect(image.width == PhotoBackdropStore.maxPixel && image.height == PhotoBackdropStore.maxPixel / 2)
        let stored = try ImageLoader.decode(contentsOf: store.fileURL(id))
        #expect(max(stored.width, stored.height) == PhotoBackdropStore.maxPixel, "the file is small too")
        let thumb = try ImageLoader.decode(contentsOf: store.thumbnailURL(id))
        #expect(max(thumb.width, thumb.height) <= PhotoBackdropStore.thumbnailMaxPixel)
    }

    @Test func onlyTheLastTwelvePhotosAreKept() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        var ids: [String] = []
        for _ in 0..<(PhotoBackdropStore.limit + 2) { ids.append(try store.add(photo(width: 20, height: 20))) }

        #expect(store.list() == Array(ids.suffix(PhotoBackdropStore.limit).reversed()))
        for evicted in ids.prefix(2) {
            #expect(store.image(id: evicted) == nil)
            #expect(!FileManager.default.fileExists(atPath: store.fileURL(evicted).path))
            #expect(!FileManager.default.fileExists(atPath: store.thumbnailURL(evicted).path))
        }
        // A photo and a thumbnail each, and the index.
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(files.count == 2 * PhotoBackdropStore.limit + 1)
    }

    /// 13 picks overflow the dozen by one: the oldest goes. With one photo named to keep, it takes a place of the
    /// twelve and the oldest others go instead, so the total stays at the limit.
    @Test func thirteenPhotosKeepTheNewestTwelveAndARememberedOneStaysInside() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        var ids: [String] = []
        for _ in 0..<13 { ids.append(try store.add(photo(width: 20, height: 20))) }
        #expect(PhotoBackdropStore.limit == 12)
        #expect(store.list() == Array(ids.suffix(12).reversed()), "the oldest of 13 is gone")

        let (other, otherDirectory) = makeStore()
        defer { try? FileManager.default.removeItem(at: otherDirectory) }
        let remembered = try other.add(photo(width: 20, height: 20))
        var newer: [String] = []
        for _ in 0..<13 { newer.append(try other.add(photo(width: 20, height: 20), keeping: [remembered])) }
        #expect(other.list().count == 12)
        #expect(other.list().contains(remembered))
        #expect(Set(other.list()).subtracting([remembered]) == Set(newer.suffix(11)))
    }

    /// The app and the share extension each hold their own store on one folder. Each listed only what it knew and
    /// deleted the other's new photo as a leftover. The lock makes every add see the last one.
    @Test func twoStoresOnOneFolderLoseNoPhoto() throws {
        let (first, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let second = PhotoBackdropStore(directory: directory)
        let data = try photo(width: 20, height: 20)
        let tally = Tally()

        DispatchQueue.concurrentPerform(iterations: PhotoBackdropStore.limit) { index in
            do {
                tally.added(try (index.isMultiple(of: 2) ? first : second).add(data))
            } catch {
                tally.failed()
            }
        }

        #expect(tally.failures == 0)
        #expect(Set(first.list()) == Set(tally.ids), "Every photo added is still listed")
        #expect(first.list().count == PhotoBackdropStore.limit)
        for id in tally.ids {
            #expect(FileManager.default.fileExists(atPath: first.fileURL(id).path))
        }
    }

    @Test func aPhotoNamedToKeepSurvivesEviction() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let kept = try store.add(photo(width: 20, height: 20))
        for _ in 0..<(PhotoBackdropStore.limit + 2) {
            try store.add(photo(width: 20, height: 20), keeping: [kept])
        }

        #expect(store.list().count == PhotoBackdropStore.limit)
        #expect(store.list().contains(kept))
        #expect(store.image(id: kept) != nil)
    }

    /// Reopening a Recent puts its photo back in the store. That pushed out the oldest photo, even when it was the
    /// default backdrop's, which then lost its image.
    @Test func restoringAPhotoKeepsTheNamedOne() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let kept = try store.add(photo())
        for _ in 1..<PhotoBackdropStore.limit { try store.add(photo(), keeping: [kept]) }
        let copy = FileManager.default.temporaryDirectory.appending(path: "shott-restore-\(UUID().uuidString).jpg")
        defer { try? FileManager.default.removeItem(at: copy) }
        try FileManager.default.copyItem(at: store.fileURL(kept), to: copy)

        let restored = UUID().uuidString
        try store.restore(id: restored, contentsOf: copy, keeping: [kept])
        #expect(store.hasPhoto(restored))
        #expect(store.hasPhoto(kept), "The default backdrop's photo is never evicted")
        #expect(store.list().count == PhotoBackdropStore.limit)
    }

    /// A picked backdrop photo is the user's own picture. Like Recent, it stays out of backups.
    @Test func backdropPhotosStayOutOfBackups() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try store.add(photo())
        let values = try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test func dataThatIsNotAnImageThrowsAndSavesNothing() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        #expect(throws: ImageLoadError.self) { try store.add(Data("not an image".utf8)) }
        #expect(store.list().isEmpty)
    }

    @Test func unknownAndUnsafeIDsLoadNothing() {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        #expect(store.image(id: UUID().uuidString) == nil)
        #expect(store.image(id: "../index") == nil)
        #expect(!store.hasPhoto(""))
    }

    // MARK: Rendering

    @Test func aPhotoFillPaintsThePhotoBehindTheScreenshot() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let blue: (r: UInt8, g: UInt8, b: UInt8) = (0, 0, 255)
        let id = try store.add(photo(color: blue))
        let backdrop = Backdrop(padding: 1, shadow: 0, fill: .photo(photoID: id, blur: 0))

        let image = try Renderer.render(RenderFixture.document(backdrop: backdrop), photos: store)

        let grid = PixelGrid(image)
        #expect(near(grid.pixel(2, 2), blue))
        #expect(near(grid.pixel(grid.width - 3, grid.height - 3), blue))
        let center = grid.pixel(grid.width / 2, grid.height / 2)
        #expect(center.r == Int(RenderFixture.orange.r), "the screenshot still sits on top")
    }

    @Test func aMissingPhotoFallsBackToTheDefaultBackdrop() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fallback = Backdrop(padding: 1, shadow: 0)
        let missing = Backdrop(padding: 1, shadow: 0, fill: .photo(photoID: UUID().uuidString, blur: 0.5))

        let expected = PixelGrid(try Renderer.render(RenderFixture.document(backdrop: fallback), photos: store))
        let actual = PixelGrid(try Renderer.render(RenderFixture.document(backdrop: missing), photos: store))

        #expect(actual.width == expected.width && actual.height == expected.height)
        for (x, y) in [(2, 2), (80, 3), (3, 250)] {
            #expect(actual.pixel(x, y) == expected.pixel(x, y))
        }
    }

    // MARK: Recents

    @Test func aRecentKeepsItsPhotoAndRestoresItAfterThePhotoStoreLostIt() async throws {
        let (photos, photoDirectory) = makeStore()
        let recentsDirectory = FileManager.default.temporaryDirectory.appending(
            path: "shott-recents-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer {
            try? FileManager.default.removeItem(at: photoDirectory)
            try? FileManager.default.removeItem(at: recentsDirectory)
        }
        let id = try photos.add(photo(color: (0, 200, 0)))
        let doc = RenderFixture.document(backdrop: Backdrop(padding: 0.5, fill: .photo(photoID: id, blur: 0.2)))
        let saved = try await RecentStore(directory: recentsDirectory, photos: photos).save(doc, id: nil)

        let (fresh, freshDirectory) = makeStore()
        defer { try? FileManager.default.removeItem(at: freshDirectory) }
        #expect(!fresh.hasPhoto(id))
        let loaded = try await RecentStore(directory: recentsDirectory, photos: fresh).load(saved.id)

        #expect(loaded.state == doc.state)
        #expect(fresh.hasPhoto(id))
        #expect(near(PixelGrid(try #require(fresh.image(id: id))).pixel(150, 100), (0, 200, 0)))
    }

    @Test func aRecentWithoutItsPhotoStillOpens() async throws {
        let (photos, photoDirectory) = makeStore()
        let recentsDirectory = FileManager.default.temporaryDirectory.appending(
            path: "shott-recents-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer {
            try? FileManager.default.removeItem(at: photoDirectory)
            try? FileManager.default.removeItem(at: recentsDirectory)
        }
        let doc = RenderFixture.document(
            backdrop: Backdrop(padding: 0.5, fill: .photo(photoID: UUID().uuidString, blur: 0)))
        let store = RecentStore(directory: recentsDirectory, photos: photos)

        let saved = try await store.save(doc, id: nil)
        let loaded = try await store.load(saved.id)

        #expect(loaded.state == doc.state)
        #expect(try Renderer.render(loaded, photos: photos).width > 0)
    }

    @Test func removeAllDeletesEveryPhotoAndTheIndex() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = try store.add(photo(color: (200, 40, 40)))
        let second = try store.add(photo(color: (40, 200, 40)))
        #expect(store.image(id: first) != nil, "the decoded copy is cached before the removal")

        try store.removeAll()

        #expect(store.list().isEmpty)
        #expect(store.image(id: first) == nil && store.image(id: second) == nil)
        let left = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        #expect(!left.contains { $0.pathExtension == "jpg" })
        try store.removeAll()
        #expect(store.list().isEmpty)
    }

    @Test func removingAPhotoDeletesItsFilesAndIndexEntryOnly() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let doomed = try store.add(photo(color: (200, 40, 40)))
        let other = try store.add(photo(color: (40, 200, 40)))
        #expect(store.image(id: doomed) != nil, "the decoded copy is cached before the removal")

        try store.remove(id: doomed)

        #expect(store.list() == [other])
        #expect(store.image(id: doomed) == nil, "the cache forgot it too")
        #expect(!FileManager.default.fileExists(atPath: store.fileURL(doomed).path))
        #expect(!FileManager.default.fileExists(atPath: store.thumbnailURL(doomed).path))
        #expect(store.image(id: other) != nil)
        #expect(PhotoBackdropStore(directory: directory).list() == [other], "the index on disk lost it")
    }

    @Test func removingAnUnknownPhotoChangesNothing() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try store.remove(id: UUID().uuidString)
        #expect(!FileManager.default.fileExists(atPath: directory.path), "no folder is made for nothing")

        let kept = try store.add(photo(width: 20, height: 20))
        let before = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        try store.remove(id: UUID().uuidString)
        try store.remove(id: "../index")

        #expect(store.list() == [kept])
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted() == before)
    }

    @Test func removeAllWithNoFolderDoesNothing() throws {
        let (store, _) = makeStore()
        try store.removeAll()
        #expect(store.list().isEmpty)
    }
}
