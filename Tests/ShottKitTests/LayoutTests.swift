import CoreGraphics
import Testing
@testable import Shott

struct LayoutTests {
    @Test func canvasAddsPaddingOnEverySide() {
        let size = Layout.canvasSize(imageSize: CGSize(width: 1179, height: 2556), padding: 100)
        #expect(size == CGSize(width: 1379, height: 2756))
    }

    @Test func zeroPaddingKeepsImageSize() {
        let image = CGSize(width: 640, height: 480)
        #expect(Layout.canvasSize(imageSize: image, padding: 0) == image)
    }
}
