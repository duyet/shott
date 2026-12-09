import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// An edit opened in the share extension (6 MP) and in the app (36 MP) keeps its boxes and crop where they were, and
/// Duplicate keeps every pixel of the original.
struct RecentRoundTripTests {
    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "shott-roundtrip-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private func makeDocument() -> ShotDocument {
        var shot = ShotImage(source: SourceImage(Fixtures.solid(width: 3000, height: 2000, (230, 120, 60))))
        shot.crop = PixelRect(x: 7, y: 11, width: 2001, height: 1203)
        shot.redactions = [Redaction(rect: PixelRect(x: 101, y: 203, width: 997, height: 61), style: .solid)]
        return ShotDocument(images: [shot])
    }

    @Test func openingSmallerAndSavingAgainLeavesTheGeometryAsItWas() async throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = RecentStore(directory: directory)
        let doc = makeDocument()
        let saved = try await store.save(doc, id: nil)
        for _ in 0..<3 {
            // The extension decodes at a small budget, then Back or the autosave saves the edit again.
            let small = try await store.load(saved.id, pixelBudget: 1_000_000)
            #expect(small.images[0].source.pixelSize.width < 3000, "The fixture must be decoded smaller")
            _ = try await store.save(small, id: saved.id)
            let full = try await store.load(saved.id)
            #expect(full.state == doc.state, "Boxes and crop must not grow or drift with each round trip")
        }
    }

    @Test func duplicateCopiesTheFilesAndKeepsEveryPixel() async throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = RecentStore(directory: directory)
        let doc = makeDocument()
        let saved = try await store.save(doc, id: nil)
        let copy = try await store.duplicate(saved.id)
        #expect(copy.id != saved.id)
        let name = "source-\(doc.images[0].id.uuidString).png"
        let original = try Data(contentsOf: directory.appending(path: "\(saved.id.uuidString)/\(name)"))
        let copied = try Data(contentsOf: directory.appending(path: "\(copy.id.uuidString)/\(name)"))
        #expect(original == copied, "The source file is copied, not decoded and encoded again")
        let loaded = try await store.load(copy.id)
        #expect(loaded.state == doc.state)
        #expect(loaded.images[0].source.pixelSize == PixelSize(width: 3000, height: 2000))
        #expect(Set(await store.list().map(\.id)) == [saved.id, copy.id])
    }

    /// Reading text must use the preview's cropped burn, or the next render burns the whole picture in again.
    @Test func theBurnForReadingTextIsTheOneThePreviewHolds() throws {
        let doc = makeDocument()
        let cache = RenderCache()
        _ = try Renderer.render(doc, maxPixel: 300, cache: cache)
        #expect(cache.burns == 1)
        _ = try Renderer.burned(doc.images[0], crop: Layout.effectiveCrop(doc.images[0]), cache: cache)
        #expect(cache.burns == 1, "Reading text reuses the preview's burned-in crop")
        _ = try Renderer.render(doc, maxPixel: 300, cache: cache)
        #expect(cache.burns == 1)
    }
}
