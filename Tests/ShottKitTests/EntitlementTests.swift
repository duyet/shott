import CoreGraphics
import Testing
@testable import Shott

struct EntitlementTests {
    private static func document(fill: Fill?) -> ShotDocument {
        let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let backdrop = fill.map { Backdrop(fill: $0) }
        return ShotDocument(source: SourceImage(context.makeImage()!), backdrop: backdrop)
    }

    @Test func noBackdropIsFree() {
        #expect(requiresPro(Self.document(fill: nil)).isEmpty)
    }

    @Test func solidColorsAreFree() {
        #expect(requiresPro(Self.document(fill: .solid(RGBA(0.2, 0.4, 0.6)))).isEmpty)
    }

    @Test func linearGradientsAreFree() {
        let fill = Fill.gradient(presetID: "ocean", style: .linear, swapped: true, angle: 45)
        #expect(requiresPro(Self.document(fill: fill)).isEmpty)
    }

    @Test func meshGradientsNeedPro() {
        let fill = Fill.gradient(presetID: "ocean", style: .mesh, swapped: false, angle: 0)
        #expect(requiresPro(Self.document(fill: fill)) == [.meshGradient])
    }

    @Test func bundledWallpapersNeedPro() {
        let fill = Fill.wallpaper(wallpaperID: "dune", blur: 0.2)
        #expect(requiresPro(Self.document(fill: fill)) == [.imageBackdrop])
    }

    @Test func customPhotosNeedPro() {
        let fill = Fill.wallpaper(wallpaperID: customPhotoWallpaperPrefix + "A1B2", blur: 0)
        #expect(requiresPro(Self.document(fill: fill)) == [.imageBackdrop, .customPhotoBackdrop])
    }

    @Test func changingOnlyTheFillChangesTheGate() {
        var doc = Self.document(fill: .gradient(presetID: "ocean", style: .mesh, swapped: false, angle: 0))
        #expect(!requiresPro(doc).isEmpty)
        doc.backdrop?.fill = .solid(RGBA(1, 1, 1))
        #expect(requiresPro(doc).isEmpty)
    }
}
