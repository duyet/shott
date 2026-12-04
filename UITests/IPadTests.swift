import UIKit
import XCTest

/// The iPad pass: Home in a centered column, the editor with each tool's panel beside the image, and Copy, in light
/// and dark and on its side. CI runs only this class on an iPad simulator. Captures land in the ui-screenshots
/// artifact, named "iPad ...".
@MainActor
final class IPadTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Runs in CI's iPad pass")
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    func testHomeAndEditorInLightAndDark() {
        let app = XCUIApplication()
        for appearance in ["light", "dark"] {
            app.launchArguments = ["-uitest", "-appearance", appearance]
            app.launch()
            XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 10), appearance)
            XCTAssertTrue(app.buttons["home.openFile"].isHittable, appearance)
            attachScreenshot("iPad Home \(appearance)")
            app.terminate()

            app.launchArguments = ["-fixture", "-uitest", "-appearance", appearance]
            app.launch()
            XCTAssertTrue(canvas(app).waitForExistence(timeout: 15), appearance)
            XCTAssertTrue(app.buttons["export.copy"].isHittable, appearance)
            attachScreenshot("iPad Canvas \(appearance)")
            app.buttons["tool.backdrop"].tap()
            XCTAssertTrue(app.buttons["panel.done"].waitForExistence(timeout: 5), appearance)
            attachScreenshot("iPad Backdrop \(appearance)")
            app.terminate()
        }
    }

    /// Each tool opens its panel in a column beside the image, so the image stays in reach. Then Copy goes back to
    /// Home with the edit in Recent.
    func testEachToolOpensBesideTheImageThenCopies() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15))

        for tool in ["backdrop", "crop", "redact", "arrow"] {
            let button = app.buttons["tool.\(tool)"]
            XCTAssertTrue(button.waitForExistence(timeout: 5), tool)
            button.tap()
            let done = app.buttons["panel.done"]
            XCTAssertTrue(done.waitForExistence(timeout: 5), tool)
            // Beside, not over: a sheet on iPad would sit centered on the image.
            XCTAssertLessThanOrEqual(
                canvas(app).frame.maxX, done.frame.minX, "The \(tool) panel opens beside the image, not over it")
            attachScreenshot("iPad Tool \(tool)")
            done.tap()
        }

        XCUIDevice.shared.orientation = .landscapeLeft
        app.buttons["tool.redact"].tap()
        let done = app.buttons["panel.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(
            canvas(app).frame.maxX, done.frame.minX, "The Hide panel opens beside the image on its side")
        attachScreenshot("iPad Landscape Hide")
        done.tap()

        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(
            app.buttons["recent.0"].waitForExistence(timeout: 15), "Copy keeps the edit and goes back to Home")
        attachScreenshot("iPad Landscape Home recent")
    }

    private func canvas(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["editor.canvas"].firstMatch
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
