import UIKit
import XCTest

/// An iPhone on its side: Home keeps a readable column, and the editor moves its bars to rails at the sides so the
/// image keeps the short height. A panel opens beside the image. Captures land in the ui-screenshots artifact.
@MainActor
final class LandscapeTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "The iPad pass runs IPadTests")
    }

    /// The simulator keeps its orientation from one test to the next, so every later test starts upright again.
    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    func testHomeAndEditorOnItsSide() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["home.openFile"].isHittable, "Files is in reach on its side")
        attachScreenshot("Landscape Home")
        app.terminate()

        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        let canvas = app.descendants(matching: .any)["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 15))
        for identifier in ["tool.backdrop", "tool.crop", "tool.redact", "tool.arrow", "export.copy", "editor.done"] {
            XCTAssertTrue(app.buttons[identifier].isHittable, "\(identifier) is in reach on its side")
        }
        // The bars sit at the sides, so the image keeps most of the short height.
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(
            canvas.frame.height, min(window.width, window.height) * 0.7, "The image keeps the height: \(canvas.frame)")
        attachScreenshot("Landscape Canvas")

        app.buttons["tool.backdrop"].tap()
        let done = app.buttons["panel.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(canvas.isHittable, "The Backdrop panel opens beside the image, not over it")
        attachScreenshot("Landscape Backdrop")
        done.tap()

        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(app.buttons["recent.0"].waitForExistence(timeout: 15), "Copy goes back to Home")
    }

    /// The screen, not the app: an app screenshot on its side comes out cut to the upright frame. The screen comes out
    /// upright too, so a capture on its side is turned back to how it looks.
    private func attachScreenshot(_ name: String) {
        var image = XCUIScreen.main.screenshot().image
        if XCUIDevice.shared.orientation.isLandscape, image.size.height > image.size.width, let pixels = image.cgImage {
            let turned = UIImage(cgImage: pixels, scale: image.scale, orientation: .left)
            let format = UIGraphicsImageRendererFormat()
            format.scale = image.scale
            image = UIGraphicsImageRenderer(size: turned.size, format: format).image { _ in
                turned.draw(at: .zero)
            }
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
