import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// An erase must never read the pixels it hides. With no pixels around the box to copy (the box covers the whole
/// buffer), it used to fall back to the mean color of the hidden pixels.
struct EraseNoGroundTests {
    /// Pseudo-random pixels from `seed`, so two seeds give two different hidden contents.
    private func noise(width: Int, height: Int, seed: UInt32) -> CGImage {
        var state = seed
        func next() -> UInt8 {
            state = state &* 1664525 &+ 1013904223
            return UInt8(truncatingIfNeeded: state >> 24)
        }
        return Fixtures.image(width: width, height: height) { _, _ in (next(), next(), next()) }
    }

    private let gray: [UInt8] = [0x8E, 0x8E, 0x93, 255]

    /// Finding from the burn-in property test, anchor `eraseWholeCrop` (P2): an erase box over the whole picture
    /// showed the mean color of what it hid, so two pictures that differ only under the box rendered differently.
    @Test func eraseOverTheWholeBufferShowsNothingOfWhatItHides() throws {
        let box = Redaction(rect: PixelRect(x: 0, y: 0, width: 40, height: 30), style: .erase)
        let a = Fixtures.pixels(try Redactor.apply([box], to: noise(width: 40, height: 30, seed: 1)))
        let b = Fixtures.pixels(try Redactor.apply([box], to: noise(width: 40, height: 30, seed: 2)))
        #expect(a == b)
        for i in stride(from: 0, to: a.count, by: 4) { #expect(Array(a[i..<(i + 4)]) == gray) }
    }

    /// Finding from the property test, seed 0x20261210 case 3 (P2): the box hangs past a crop's edges, so in the
    /// crop it covers everything and has no ring. One output pixel (the render was scaled to 1 pixel) depended on
    /// the hidden content. Same cause as the whole-buffer case, reached through `Renderer.burned`'s crop.
    @Test func eraseBoxCoveringACropIsIndependentOfTheCroppedPixels() throws {
        let crop = PixelRect(x: 15, y: 27, width: 28, height: 32)
        let box = Redaction(rect: PixelRect(x: 15, y: 27, width: 32, height: 43), style: .erase)
        func burned(seed: UInt32) throws -> [UInt8] {
            var shot = ShotImage(source: SourceImage(noise(width: 50, height: 85, seed: seed)))
            shot.crop = crop
            shot.redactions = [box]
            return Fixtures.pixels(try Renderer.burned(shot, crop: crop, cache: nil))
        }
        let a = try burned(seed: 3)
        #expect(a == (try burned(seed: 4)))
        #expect(a.count == 28 * 32 * 4)
        for i in stride(from: 0, to: a.count, by: 4) { #expect(Array(a[i..<(i + 4)]) == gray) }
    }

    /// The fill is only for a box with no ground. A box with a side that has pixels still copies them.
    @Test func eraseWithOnePixelOfGroundStillCopiesTheGround() throws {
        let image = Fixtures.solid(width: 20, height: 10, (10, 20, 30))
        let box = Redaction(rect: PixelRect(x: 0, y: 0, width: 19, height: 10), style: .erase)
        let after = Fixtures.pixels(try Redactor.apply([box], to: image))
        for i in stride(from: 0, to: after.count, by: 4) { #expect(Array(after[i..<(i + 4)]) == [10, 20, 30, 255]) }
    }
}
