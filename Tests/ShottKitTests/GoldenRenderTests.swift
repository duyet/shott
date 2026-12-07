import CoreGraphics
import CryptoKit
import Foundation
import Testing
@testable import Shott

/// Renders of fixed edits, held to the exact pixels they had before several images could share one edit. A change to
/// the render pipeline that moves one pixel of a one-image edit fails here.
struct GoldenRenderTests {
    static let expected: [String: String] = [:]

    private static func shot(width: Int, height: Int) -> ShotDocument {
        ShotDocument(source: SourceImage(Fixtures.noise(width: width, height: height)))
    }

    static func plain() -> ShotDocument {
        var doc = shot(width: 120, height: 240)
        doc.crop = PixelRect(x: 10, y: 20, width: 90, height: 180)
        doc.redactions = [
            Redaction(rect: PixelRect(x: 12, y: 24, width: 40, height: 30), style: .blur),
            Redaction(rect: PixelRect(x: 50, y: 60, width: 40, height: 40), style: .pixelate, strength: 0.5),
            Redaction(rect: PixelRect(x: 20, y: 120, width: 60, height: 20), style: .solid, tint: .ink),
            Redaction(rect: PixelRect(x: 30, y: 150, width: 50, height: 30), style: .erase, tint: .coral),
        ]
        return doc
    }

    static func marked() -> ShotDocument {
        var doc = shot(width: 160, height: 300)
        doc.quarters = 1
        doc.crop = PixelRect(x: 10, y: 8, width: 270, height: 140)
        doc.redactions = [
            Redaction(
                rect: PixelRect(x: 20, y: 20, width: 100, height: 40), style: .blur,
                target: .text(boxes: [
                    PixelRect(x: 24, y: 24, width: 30, height: 12), PixelRect(x: 60, y: 30, width: 40, height: 14),
                ]), tint: .blue)
        ]
        doc.strokes = [
            Stroke(kind: .marker, points: [PixelPoint(x: 30, y: 100), PixelPoint(x: 90, y: 110), PixelPoint(x: 150, y: 96)]),
            Stroke(kind: .pen, points: [PixelPoint(x: 160, y: 40), PixelPoint(x: 200, y: 70)], width: 0.6, tint: .ink),
        ]
        doc.arrows = [
            Arrow(start: PixelPoint(x: 40, y: 130), control: PixelPoint(x: 120, y: 90), end: PixelPoint(x: 220, y: 120)),
            Arrow(start: PixelPoint(x: 250, y: 20), end: PixelPoint(x: 180, y: 60), style: .double, tint: .white),
        ]
        doc.texts = [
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
        doc.texts = [TextNote(string: "Hi", center: PixelPoint(x: 50, y: 30), style: .highlight, font: .mono)]
        return doc
    }

    static var cases: [(name: String, doc: ShotDocument, maxPixel: Int?)] {
        [
            ("plain", plain(), nil),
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
}
