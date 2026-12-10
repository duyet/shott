import CoreGraphics
import CryptoKit
import Foundation
import Testing
@testable import Shott

/// Renders of fixed edits, held to the exact pixels they had before several images could share one edit. A change to
/// the render pipeline that moves one pixel of a one-image edit fails here.
struct GoldenRenderTests {
    /// "plain", "bare-small" and "solid" are from CI run 47837856600, before the model held several images. "marked"
    /// and "marked-small" are from CI run 48229634223, after marks moved onto the canvas over the backdrop
    /// (docs/design/canvas-marks.md).
    static let expected: [String: String] = [
        "plain": "90x180-66c17fa171a8c6573b53ffbc836fa6d2",
        "bare-small": "200x104-1ed6430565e043090db611a1eb9cc4cd",
        "marked": "314x314-61fba87de11464e4c111d25031544568",
        "marked-small": "180x180-6dc4a30d84b8581d8b1b3a318e36258f",
        "solid": "136x242-6f56dc623f0cdb16c0654e4eb057effb",
    ]

    private static func shot(width: Int, height: Int) -> ShotDocument {
        ShotDocument(source: SourceImage(Fixtures.noise(width: width, height: height)))
    }

    static func plain() -> ShotDocument {
        var doc = shot(width: 120, height: 240)
        doc.activeImage.crop = PixelRect(x: 10, y: 20, width: 90, height: 180)
        doc.activeImage.redactions = [
            Redaction(rect: PixelRect(x: 12, y: 24, width: 40, height: 30), style: .blur),
            Redaction(rect: PixelRect(x: 50, y: 60, width: 40, height: 40), style: .pixelate, strength: 0.5),
            Redaction(rect: PixelRect(x: 20, y: 120, width: 60, height: 20), style: .solid, tint: .ink),
            Redaction(rect: PixelRect(x: 30, y: 150, width: 50, height: 30), style: .erase, tint: .coral),
        ]
        return doc
    }

    static func marked() -> ShotDocument {
        var doc = shot(width: 160, height: 300)
        doc.activeImage.quarters = 1
        doc.activeImage.crop = PixelRect(x: 10, y: 8, width: 270, height: 140)
        doc.activeImage.redactions = [
            Redaction(
                rect: PixelRect(x: 20, y: 20, width: 100, height: 40), style: .blur,
                target: .text(boxes: [
                    PixelRect(x: 24, y: 24, width: 30, height: 12), PixelRect(x: 60, y: 30, width: 40, height: 14),
                ]), tint: .blue)
        ]
        doc.activeImage.strokes = [
            Stroke(
                kind: .marker,
                points: [PixelPoint(x: 30, y: 100), PixelPoint(x: 90, y: 110), PixelPoint(x: 150, y: 96)]),
            Stroke(kind: .pen, points: [PixelPoint(x: 160, y: 40), PixelPoint(x: 200, y: 70)], width: 0.6, tint: .ink),
        ]
        doc.activeImage.arrows = [
            Arrow(
                start: PixelPoint(x: 40, y: 130), control: PixelPoint(x: 120, y: 90), end: PixelPoint(x: 220, y: 120)),
            Arrow(start: PixelPoint(x: 250, y: 20), end: PixelPoint(x: 180, y: 60), style: .double, tint: .white),
        ]
        doc.activeImage.texts = [
            TextNote(string: "Look here", center: PixelPoint(x: 140, y: 40)),
            TextNote(
                string: "two\nlines", center: PixelPoint(x: 230, y: 110), rotation: 0.2, style: .outline, font: .serif,
                tint: .blue),
        ]
        doc.backdrop = Backdrop(
            padding: 0.4, shadow: 0.3, inset: 0.3, outerRadius: 0.2, innerRadius: 0.5, aspect: .square, offsetX: 0.3,
            fill: .gradient(presetID: "ocean", style: .linear, swapped: true, angle: 30))
        return doc
    }

    static func solid() -> ShotDocument {
        var doc = shot(width: 100, height: 200)
        doc.backdrop = Backdrop(
            padding: 0.6, shadow: 0.6, aspect: .story9x16, offsetY: -0.5, fill: .solid(RGBA(0.9, 0.8, 0.7, 1)))
        doc.activeImage.texts = [
            TextNote(string: "Hi", center: PixelPoint(x: 50, y: 30), style: .highlight, font: .mono)
        ]
        return doc
    }

    /// Marks with no backdrop, scaled down: the marks are drawn at the output size.
    static func bare() -> ShotDocument {
        var doc = marked()
        doc.backdrop = nil
        return doc
    }

    static var cases: [(name: String, doc: ShotDocument, maxPixel: Int?)] {
        [
            ("plain", plain(), nil),
            ("bare-small", bare(), 200),
            ("marked", marked(), nil),
            ("marked-small", marked(), 180),
            ("solid", solid(), nil),
        ]
    }

    /// The size and a SHA-256 of the premultiplied sRGB bytes.
    static func fingerprint(_ image: CGImage) -> String {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        bytes.withUnsafeMutableBytes { raw in
            let ctx = CGContext(
                data: raw.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: Raster.srgb,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        let digest = SHA256.hash(data: Data(bytes)).map { String(format: "%02x", $0) }.joined()
        return "\(image.width)x\(image.height)-\(digest.prefix(32))"
    }

    @Test func oneImageRendersMatchTheGoldens() throws {
        for golden in Self.cases {
            let print = Self.fingerprint(try Renderer.render(golden.doc, maxPixel: golden.maxPixel, photos: .shared))
            Swift.print("golden \(golden.name)=\(print)")
            #expect(Self.expected[golden.name] == print, "golden \(golden.name)=\(print)")
        }
    }

    /// The editor always renders through a cache. A cached render, and the second one that reuses it, match the
    /// uncached one.
    @Test func cachedRendersMatchUncached() throws {
        for golden in Self.cases {
            let cache = RenderCache()
            let plain = Self.fingerprint(try Renderer.render(golden.doc, maxPixel: golden.maxPixel))
            for _ in 0..<2 {
                let cached = try Renderer.render(golden.doc, maxPixel: golden.maxPixel, cache: cache)
                #expect(Self.fingerprint(cached) == plain, "\(golden.name)")
            }
        }
    }

    private static func folder() throws -> (store: RecentStore, directory: URL, id: UUID) {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "shott-golden-\(UUID().uuidString)", directoryHint: .isDirectory)
        let id = UUID(uuidString: "6F1C2B8E-0F5A-4B8E-9C1D-2A3B4C5D6E7F")!
        let folder = directory.appending(path: id.uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Exporter.pngData(Fixtures.noise(width: 100, height: 200)).write(to: folder.appending(path: "source.png"))
        return (RecentStore(directory: directory), directory, id)
    }

    private static func write(_ json: String, in directory: URL, id: UUID) throws {
        try Data(json.utf8).write(to: directory.appending(path: id.uuidString).appending(path: "document.json"))
    }

    /// An edit saved by 0.1.23, before drawing: one screenshot, its fields at the top of the state.
    static let savedBy0123 = """
        {"edit":{"id":"6F1C2B8E-0F5A-4B8E-9C1D-2A3B4C5D6E7F","createdAt":0,"updatedAt":1,\
        "pixelSize":{"width":100,"height":200}},\
        "state":{"crop":{"x":10,"y":20,"width":60,"height":120},\
        "backdrop":{"padding":0.2,"shadow":0.3,"inset":0,"outerRadius":0,"innerRadius":0.5,"aspect":"auto",\
        "offsetX":0,"offsetY":0,"fill":{"gradient":{"presetID":"ocean","style":"linear","swapped":false,"angle":0}}},\
        "redactions":[{"id":"0B0C0D0E-1111-2222-3333-444455556666","rect":{"x":12,"y":30,"width":20,"height":10},\
        "style":"pixelate","target":{"text":{"boxes":[{"x":12,"y":30,"width":8,"height":10}]}},"tint":"#12AB34",\
        "strength":0.5}],"quarters":1,\
        "arrows":[{"id":"1B0C0D0E-1111-2222-3333-444455556666","start":{"x":5,"y":6},"control":{"x":20,"y":30},\
        "end":{"x":40,"y":50},"style":"line","width":0.4,"tint":"coral"}],\
        "texts":[{"id":"2B0C0D0E-1111-2222-3333-444455556666","string":"Hi","center":{"x":30,"y":40},"size":0.35,\
        "rotation":0,"style":"label","font":"rounded","align":"center","tint":"ink"}]},\
        "sourceSize":{"width":100,"height":200}}
        """

    /// An edit saved before arrows, text, turns or a recorded source size.
    static let savedBeforeArrows = """
        {"edit":{"id":"6F1C2B8E-0F5A-4B8E-9C1D-2A3B4C5D6E7F","createdAt":0,"updatedAt":1,\
        "pixelSize":{"width":100,"height":200}},\
        "state":{"crop":{"x":0,"y":0,"width":100,"height":200},\
        "redactions":[{"id":"0B0C0D0E-1111-2222-3333-444455556666","rect":{"x":12,"y":30,"width":20,"height":10},\
        "style":"blur","target":{"area":{}}}]}}
        """

    @Test func anEditSavedBy0123Opens() async throws {
        let (store, directory, id) = try Self.folder()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Self.write(Self.savedBy0123, in: directory, id: id)
        #expect(await store.list().map(\.id) == [id])
        let doc = try await store.load(id)
        #expect(doc.activeImage.source.pixelSize == PixelSize(width: 100, height: 200))
        #expect(doc.activeImage.quarters == 1)
        #expect(doc.activeImage.crop == PixelRect(x: 10, y: 20, width: 60, height: 120))
        #expect(doc.activeImage.redactions.first?.tint == .custom(rgb: 0x12AB34))
        #expect(
            doc.activeImage.redactions.first?.target == .text(boxes: [PixelRect(x: 12, y: 30, width: 8, height: 10)]))
        #expect(doc.activeImage.arrows.map(\.style) == [.line])
        #expect(doc.activeImage.texts.map(\.string) == ["Hi"])
        #expect(doc.activeImage.strokes.isEmpty)
        #expect(doc.activeImage.offset == .zero, "Saved before a screenshot could be moved")
        #expect(doc.backdrop?.padding == 0.2)
        _ = try Renderer.render(doc)
    }

    @Test func anEditSavedBeforeArrowsOpens() async throws {
        let (store, directory, id) = try Self.folder()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Self.write(Self.savedBeforeArrows, in: directory, id: id)
        let doc = try await store.load(id)
        #expect(doc.backdrop == nil)
        #expect(doc.activeImage.quarters == 0)
        #expect(doc.activeImage.redactions.map(\.style) == [.blur])
        #expect(doc.activeImage.redactions.first?.tint == .gray && doc.activeImage.redactions.first?.strength == 1)
        #expect(doc.activeImage.arrows.isEmpty && doc.activeImage.texts.isEmpty && doc.activeImage.strokes.isEmpty)
    }
}
