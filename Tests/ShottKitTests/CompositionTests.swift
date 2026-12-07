import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// Several screenshots laid out on one backdrop.
struct CompositionTests {
    private static let red: (UInt8, UInt8, UInt8) = (220, 30, 30)
    private static let blue: (UInt8, UInt8, UInt8) = (30, 60, 220)

    private func shot(_ width: Int, _ height: Int, _ color: (UInt8, UInt8, UInt8) = (230, 120, 60)) -> ShotImage {
        ShotImage(source: SourceImage(Fixtures.solid(width: width, height: height, color)))
    }

    private func document(
        _ images: [ShotImage], backdrop: Backdrop? = nil, style: Arrangement.Style = .row, gap: Double = 0.3,
        align: Arrangement.Align = .center, matchSizes: Bool = true
    ) -> ShotDocument {
        ShotDocument(
            images: images, backdrop: backdrop,
            arrangement: Arrangement(style: style, gap: gap, align: align, matchSizes: matchSizes))
    }

    @Test func aRowMatchesHeightsAndKeepsTheGap() {
        let doc = document([shot(100, 200), shot(50, 100)], gap: 1)
        let layout = Layout.composition(for: doc)
        let first = layout.placements[0].imageRect
        let second = layout.placements[1].imageRect
        #expect(first.height == 150 && second.height == 150, "Both take the median height")
        #expect(first.width == 75 && second.width == 75)
        let gap = Layout.gapFraction * 75
        #expect(abs(Double(second.minX - first.maxX) - gap) < 0.001)
        #expect(layout.size == PixelSize(width: Int((150 + gap).rounded(.up)), height: 150))
    }

    @Test func aRowWithoutMatchingAlignsCards() {
        let images = [shot(100, 200), shot(100, 100)]
        let top = Layout.composition(for: document(images, align: .start, matchSizes: false))
        let middle = Layout.composition(for: document(images, align: .center, matchSizes: false))
        let bottom = Layout.composition(for: document(images, align: .end, matchSizes: false))
        #expect(top.placements[1].imageRect.minY == 0)
        #expect(middle.placements[1].imageRect.midY == 100)
        #expect(bottom.placements[1].imageRect.maxY == 200)
        #expect(top.placements[1].imageRect.size == CGSize(width: 100, height: 100), "Each keeps its own pixels")
    }

    @Test func aColumnStacksAndMatchesWidths() {
        let doc = document([shot(100, 50), shot(200, 100), shot(300, 100)], style: .column, gap: 0)
        let layout = Layout.composition(for: doc)
        #expect(layout.placements.allSatisfy { $0.imageRect.width == 200 }, "The median width")
        for pair in zip(layout.placements, layout.placements.dropFirst()) {
            #expect(abs(pair.1.imageRect.minY - pair.0.imageRect.maxY) < 0.001)
        }
        #expect(layout.size.width == 200)
    }

    @Test func aGridOfFourIsTwoByTwo() {
        let doc = document((0..<4).map { _ in shot(100, 100) }, style: .grid, gap: 0)
        let layout = Layout.composition(for: doc)
        let origins = layout.placements.map(\.imageRect.origin)
        #expect(
            origins == [
                CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0), CGPoint(x: 0, y: 100), CGPoint(x: 100, y: 100),
            ])
        #expect(layout.size == PixelSize(width: 200, height: 200))
    }

    @Test func aCascadeOverlapsAndTiltsEachWayInTurn() {
        let doc = document([shot(90, 180), shot(90, 180), shot(90, 180)], style: .cascade, gap: 0)
        let layout = Layout.composition(for: doc)
        let rects = layout.placements.map(\.cardRect)
        #expect(abs(rects[1].minX - rects[0].minX - 60) < 0.001, "Each overlaps the one before by a third")
        #expect(layout.placements[0].rotation == -Layout.cascadeTilt)
        #expect(layout.placements[1].rotation == Layout.cascadeTilt)
        #expect(layout.placements[2].rotation == -Layout.cascadeTilt)
        #expect(Double(layout.size.width) > 210, "The tilted cards need more room than flat ones")
    }

    /// Later screenshots are drawn over earlier ones, so the overlap of a cascade shows the second.
    @Test func laterScreenshotsAreDrawnOnTop() throws {
        let doc = document([shot(90, 180, Self.red), shot(90, 180, Self.blue)], style: .cascade, gap: 0)
        let layout = Layout.composition(for: doc)
        let overlap = layout.placements[0].cardRect.intersection(layout.placements[1].cardRect)
        let grid = PixelGrid(try Renderer.render(doc))
        let pixel = grid.pixel(Int(overlap.midX), Int(overlap.midY))
        #expect(pixel.b > 150 && pixel.r < 100)
    }

    /// With no backdrop the gaps stay clear, so the copied picture shows what is under it.
    @Test func withoutABackdropTheGapsAreTransparent() throws {
        let doc = document([shot(100, 100, Self.red), shot(100, 100, Self.blue)], gap: 1)
        let layout = Layout.composition(for: doc)
        let grid = PixelGrid(try Renderer.render(doc))
        #expect(grid.width == layout.size.width && grid.height == layout.size.height)
        let gapX = Int((layout.placements[0].imageRect.maxX + layout.placements[1].imageRect.minX) / 2)
        #expect(grid.pixel(gapX, 50).a == 0)
        #expect(grid.pixel(50, 50).r > 200 && grid.pixel(50, 50).a == 255)
        #expect(grid.pixel(grid.width - 50, 50).b > 200)
    }

    @Test func aBackdropFillsTheGapsAndPadsTheGroup() throws {
        let backdrop = Backdrop(padding: 1, shadow: 0, innerRadius: 0, fill: .solid(RGBA(0, 1, 0, 1)))
        let doc = document([shot(100, 100, Self.red), shot(100, 100, Self.blue)], backdrop: backdrop, gap: 1)
        let layout = Layout.composition(for: doc)
        let padding = Int((Layout.maxPaddingFraction * 100).rounded())
        #expect(Double(layout.placements[0].imageRect.minX) == Double(padding))
        #expect(layout.size.height == 100 + 2 * padding)
        let grid = PixelGrid(try Renderer.render(doc))
        let gapX = Int((layout.placements[0].imageRect.maxX + layout.placements[1].imageRect.minX) / 2)
        let gap = grid.pixel(gapX, grid.height / 2)
        #expect(gap.g == 255 && gap.r == 0 && gap.a == 255)
    }

    @Test func anAspectAndAnOffsetPlaceTheGroup() {
        let backdrop = Backdrop(padding: 0, aspect: .square, offsetY: 1)
        let doc = document([shot(100, 100), shot(100, 100)], backdrop: backdrop, gap: 0)
        let layout = Layout.composition(for: doc)
        #expect(layout.size == PixelSize(width: 200, height: 200))
        #expect(layout.group.maxY == 200, "An offset of 1 puts the group at the bottom")
    }

    @Test func aPlacementMapsCanvasPointsBackToImagePixels() {
        var image = shot(200, 400)
        image.crop = PixelRect(x: 20, y: 40, width: 100, height: 200)
        let doc = document([image, shot(100, 200)], gap: 0)
        let placement = Layout.composition(for: doc).placements[0]
        let center = CGPoint(x: placement.imageRect.midX, y: placement.imageRect.midY)
        let point = placement.imagePoint(of: center)
        #expect(abs(point.x - 70) < 0.001 && abs(point.y - 140) < 0.001)

        let tilted = Layout.composition(for: document([shot(100, 200), shot(100, 200)], style: .cascade))
            .placements[1]
        let middle = CGPoint(x: tilted.cardRect.midX, y: tilted.cardRect.midY)
        #expect(tilted.contains(middle))
        let mapped = tilted.imagePoint(of: middle)
        #expect(abs(mapped.x - 50) < 0.001 && abs(mapped.y - 100) < 0.001, "The center stays put under a tilt")
    }

    @Test func screenshotsShareTheDecodeBudget() {
        #expect(ImageLoader.pixelBudget(among: 1) == ImageLoader.maxPixelCount)
        #expect(ImageLoader.pixelBudget(among: 6) == ImageLoader.maxPixelCount / 6)
        #expect(ImageLoader.pixelBudget(among: 20) == ImageLoader.sharedPixelFloor, "Words stay readable")
        #expect(ImageLoader.pixelBudget(sharing: 1_000_000, among: 2) == 1_000_000, "Never over the whole budget")
    }

    @Test func severalScreenshotsSaveAndReopen() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-multi-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = RecentStore(directory: directory)
        var second = shot(60, 120, Self.blue)
        second.redactions = [Redaction(rect: PixelRect(x: 1, y: 2, width: 10, height: 10), style: .solid)]
        let doc = document(
            [shot(100, 200, Self.red), second], backdrop: Backdrop(), style: .grid, gap: 0.6, align: .end)
        let saved = try await store.save(doc, id: nil)
        #expect(saved.pixelSize == Renderer.outputSize(canvas: Layout.composition(for: doc).size))
        let loaded = try await store.load(saved.id)
        #expect(loaded.state == doc.state)
        #expect(loaded.images.map(\.source.pixelSize) == doc.images.map(\.source.pixelSize))
        let files = try FileManager.default.contentsOfDirectory(
            atPath: directory.appending(path: saved.id.uuidString).path)
        #expect(files.filter { $0.hasPrefix("source") }.count == 2)
    }

    /// The share extension edits one screenshot. Three at the shared floor would decode 10 MP in a process that iOS
    /// ends at about 120 MB, so its stack lists only edits of one.
    @Test func theExtensionsRecentListLeavesOutEditsOfSeveralScreenshots() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-multi-list-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = RecentStore(directory: directory)
        let one = try await store.save(document([shot(100, 200)]), id: nil)
        let three = try await store.save(document([shot(100, 200), shot(100, 200), shot(100, 200)]), id: nil)
        #expect(Set(await store.list().map(\.id)) == [one.id, three.id])
        #expect(await store.list(maxImages: 1).map(\.id) == [one.id])
    }

    /// The crop view renders one screenshot. That must not evict the others, which burn in again after the crop.
    @Test func renderingPartOfAnEditLeavesTheOtherScreenshotsCached() throws {
        let doc = document([shot(100, 200), shot(100, 200)], backdrop: Backdrop())
        let cache = RenderCache()
        _ = try Renderer.render(doc, maxPixel: 300, cache: cache)
        #expect(cache.burns == 2)
        var one = doc
        one.remove(doc.images[1].id)
        _ = try Renderer.render(one, maxPixel: 300, cache: cache, prunesCache: false)
        _ = try Renderer.render(doc, maxPixel: 300, cache: cache)
        #expect(cache.burns == 2, "Nothing burned in twice")
    }

    @Test func aRenderCacheKeepsEveryScreenshot() throws {
        let doc = document([shot(100, 200), shot(100, 200)], backdrop: Backdrop())
        let cache = RenderCache()
        _ = try Renderer.render(doc, maxPixel: 300, cache: cache)
        _ = try Renderer.render(doc, maxPixel: 600, cache: cache)
        #expect(cache.burns == 2, "Each screenshot burns in once")
        #expect(
            Fixtures.pixels(try Renderer.render(doc, cache: cache)) == Fixtures.pixels(try Renderer.render(doc)))
    }
}
