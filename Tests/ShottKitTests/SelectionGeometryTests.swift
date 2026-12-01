import CoreGraphics
import Testing
@testable import Shott

struct SelectionGeometryTests {
    private let crop = PixelRect(x: 100, y: 200, width: 600, height: 1200)
    private let display = CGSize(width: 150, height: 300)

    @Test func aDragMapsToSourcePixelsThroughTheCropAndTheDisplayScale() {
        let rect = SelectionGeometry.pixelRect(
            from: CGPoint(x: 10, y: 20), to: CGPoint(x: 60, y: 45), displaySize: display, crop: crop)
        // The image is shown at a quarter of its size, so 1 point is 4 pixels, shifted by the crop origin.
        #expect(rect == PixelRect(x: 140, y: 280, width: 200, height: 100))
    }

    @Test func theDragDirectionDoesNotMatter() {
        let forward = SelectionGeometry.pixelRect(
            from: CGPoint(x: 10, y: 20), to: CGPoint(x: 60, y: 45), displaySize: display, crop: crop)
        let backward = SelectionGeometry.pixelRect(
            from: CGPoint(x: 60, y: 45), to: CGPoint(x: 10, y: 20), displaySize: display, crop: crop)
        #expect(forward == backward)
    }

    @Test func aDragPastTheImageEdgeIsClampedToTheCrop() {
        let rect = SelectionGeometry.pixelRect(
            from: CGPoint(x: -40, y: 280), to: CGPoint(x: 400, y: 900), displaySize: display, crop: crop)
        #expect(rect == PixelRect(x: 100, y: 1320, width: 600, height: 80))
    }

    @Test func aTapIsNotADrag() {
        let rect = SelectionGeometry.pixelRect(
            from: CGPoint(x: 50, y: 50), to: CGPoint(x: 51, y: 50.5), displaySize: display, crop: crop)
        #expect(rect == nil)
    }

    @Test func aStoredRectDrawsBackWhereItWasDragged() {
        let stored = PixelRect(x: 140, y: 280, width: 200, height: 100)
        let frame = SelectionGeometry.displayRect(stored, displaySize: display, crop: crop)
        #expect(frame == CGRect(x: 10, y: 20, width: 50, height: 25))
    }

    @Test func theSamePixelsComeBackAtAnyDisplaySize() {
        // Zooming the canvas only changes how large the image is drawn. The pixels a drag covers must not move.
        let small = SelectionGeometry.pixelRect(
            from: CGPoint(x: 10, y: 20), to: CGPoint(x: 60, y: 45), displaySize: display, crop: crop)
        let large = SelectionGeometry.pixelRect(
            from: CGPoint(x: 40, y: 80), to: CGPoint(x: 240, y: 180),
            displaySize: CGSize(width: 600, height: 1200), crop: crop)
        #expect(small == large)
    }
}
