import CoreGraphics
import Foundation
import Testing
@testable import Shott

struct OrientationTests {
    @Test func aClockwiseTurnMovesTheTopLeftCornerToTheTopOfTheNewRightSide() {
        let size = PixelSize(width: 4, height: 2)
        let turned = Orientation.rotateCW(PixelRect(x: 0, y: 0, width: 1, height: 1), in: size)
        #expect(turned == PixelRect(x: 1, y: 0, width: 1, height: 1))
        #expect(Orientation.size(size, quarters: 1) == PixelSize(width: 2, height: 4))
    }

    /// Row 0 is the top. A red pixel at (0, 0) of a 4×2 image lands at (1, 0) of the 2×4 image.
    @Test func rotatingThePixelsMatchesTheRectangle() throws {
        var bytes = [UInt8](repeating: 0, count: 4 * 2 * 4)
        bytes[0] = 255
        bytes[3] = 255
        var buffer = PixelBuffer(width: 4, height: 2, bytes: bytes)
        buffer.rotateClockwise()
        #expect(buffer.width == 2)
        #expect(buffer.height == 4)
        let pixel = buffer.pixel(1, 0)
        #expect(pixel.x == 255)
        #expect(pixel.y == 0)
        #expect(pixel.w == 255)
        let elsewhere = buffer.pixel(0, 0)
        #expect(elsewhere.x == 0)
    }

    @Test func theRendererTurnsBeforeItCrops() throws {
        let image = Fixtures.image(width: 4, height: 2) { x, y in
            (x == 0 && y == 0) ? (255, 0, 0) : (0, 0, 0)
        }
        var doc = ShotDocument(source: SourceImage(image))
        doc.activeImage.quarters = 1
        doc.activeImage.crop = PixelRect(Orientation.size(PixelSize(width: 4, height: 2), quarters: 1))
        let out = try Renderer.render(doc)
        #expect(out.width == 2)
        #expect(out.height == 4)
        let pixels = Fixtures.pixels(out)
        let red = (0 * 2 + 1) * 4
        #expect(Array(pixels[red..<(red + 3)]) == [255, 0, 0])
    }

    /// The area a text box was drawn over turns with the box, or Area after a turn would hide the wrong place.
    @Test func theDrawnAreaTurnsWithTheBox() {
        let word = PixelRect(x: 3, y: 2, width: 5, height: 2)
        let box = Redaction(
            rect: PixelRect(x: 2, y: 1, width: 7, height: 4), style: .blur, target: .text(boxes: [word]),
            drawn: PixelRect(x: 1, y: 0, width: 9, height: 6))
        var size = PixelSize(width: 12, height: 8)
        var turned = box
        for _ in 0..<4 {
            turned = Orientation.rotateCW(turned, in: size)
            size = PixelSize(width: size.height, height: size.width)
        }
        #expect(turned == box)

        let start = PixelSize(width: 12, height: 8)
        let once = Orientation.rotateCW(box, in: start)
        #expect(once.drawn == Orientation.rotateCW(PixelRect(x: 1, y: 0, width: 9, height: 6), in: start))
        #expect(once.drawn != box.drawn)
    }

    /// The word boxes of a text box turn with the frame, as the box's own rect does.
    @Test func wordBoxesTurnWithTheFrameAsARedactionDoes() {
        let boxes = [PixelRect(x: 3, y: 2, width: 5, height: 2), PixelRect(x: 0, y: 1, width: 2, height: 4)]
        let size = PixelSize(width: 12, height: 8)
        #expect(
            Orientation.rotateCW(boxes, in: size, quarters: 1)
                == boxes.map { Orientation.rotateCW($0, in: size) })
        #expect(Orientation.rotateCW(boxes, in: size, quarters: 4) == boxes)
    }

    @Test func anEditSavedBeforeRotationStaysUpright() throws {
        let state = ImageState(id: UUID(), crop: PixelRect(x: 0, y: 0, width: 4, height: 2), redactions: [])
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as! [String: Any]
        json.removeValue(forKey: "quarters")
        let old = try JSONDecoder().decode(ImageState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.quarters == 0)
        #expect(old.crop == state.crop)
    }
}
