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

    @Test func withABackdropTheScreenshotFrameIsScaledFromTheCanvas() {
        // A 1000 x 2000 canvas with the screenshot at (100, 200), drawn at a fifth of its size.
        let frame = SelectionGeometry.imageFrame(
            canvas: PixelSize(width: 1000, height: 2000), imageRect: CGRect(x: 100, y: 200, width: 800, height: 1600),
            displaySize: CGSize(width: 200, height: 400))
        #expect(frame == CGRect(x: 20, y: 40, width: 160, height: 320))
    }

    @Test func aPressThatBarelyMovedIsATapAtAnyZoom() {
        // The translation is in the unscaled image space, so on screen it is that many points times the zoom.
        #expect(SelectionGeometry.isTap(CGSize(width: 3, height: 0), zoom: 1))
        #expect(!SelectionGeometry.isTap(CGSize(width: 3, height: 0), zoom: 4))
        #expect(SelectionGeometry.isTap(CGSize(width: 6, height: 7), zoom: 1))
        #expect(!SelectionGeometry.isTap(CGSize(width: 8, height: 7), zoom: 1))
    }

    @Test func aMappingRoundTripsBetweenPixelsAndPoints() {
        let mapping = ImageMapping(
            imageFrame: CGRect(x: 30, y: 12, width: 300, height: 200),
            crop: PixelRect(x: 10, y: 20, width: 600, height: 400))
        #expect(abs(mapping.scale - 0.5) < 0.0001)
        let point = CGPoint(x: 123.5, y: 77.25)
        let back = mapping.display(mapping.pixel(point))
        #expect(abs(back.x - point.x) < 0.001 && abs(back.y - point.y) < 0.001)
    }

    @Test func theNearestCornerWinsOnASmallBox() {
        let frame = CGRect(x: 100, y: 100, width: 20, height: 20)
        #expect(SelectionGeometry.corner(near: CGPoint(x: 104, y: 103), of: frame, reach: 22) == .topLeading)
        #expect(SelectionGeometry.corner(near: CGPoint(x: 119, y: 121), of: frame, reach: 22) == .bottomTrailing)
        #expect(SelectionGeometry.corner(near: CGPoint(x: 200, y: 200), of: frame, reach: 22) == nil)
    }
}
