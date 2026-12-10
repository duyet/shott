import CoreGraphics
import Testing
@testable import Shott

/// The canvas zooms far out and far in, with ends that give a little under a pinch and never let the zoom run away.
struct ZoomRangeTests {
    /// The picture can shrink to a tenth, and grow to 64 times or until a pixel is 40 points, whichever is more.
    @Test func theEndsFollowThePicture() {
        #expect(ZoomRange(pointsPerPixel: 1).lower == 0.1)
        #expect(ZoomRange(pointsPerPixel: 1).upper == 64, "A small picture stops at 64 times")
        #expect(ZoomRange(pointsPerPixel: 0.1).upper == 400, "A big one goes on until a pixel is 40 points")
        #expect(ZoomRange(pointsPerPixel: 0).upper == ZoomRange.highest, "The math stays bounded")
    }

    /// Inside the range a pinch is followed exactly. Past an end it still moves, but less and less, and it settles on
    /// the end.
    @Test func aPinchPastAnEndIsHeldBack() {
        let range = ZoomRange(pointsPerPixel: 1)
        #expect(range.rubberBanded(0.5) == 0.5 && range.rubberBanded(8) == 8)
        let under = range.rubberBanded(0.05)
        #expect(under < 0.1 && under > 0.05, "Below the end it gives, but not all the way")
        let over = range.rubberBanded(128)
        #expect(over > 64 && over < 128)
        #expect(range.rubberBanded(256) > over, "It keeps moving, so the end is never a hard stop")
        #expect(range.clamped(under) == 0.1 && range.clamped(over) == 64)
        #expect(range.rubberBanded(0) > 0, "A zero pinch is still a zoom the picture can draw")
    }
}
