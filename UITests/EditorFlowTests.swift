import XCTest

@MainActor
final class EditorFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// With the Backdrop panel open, dragging the screenshot moves it on the backdrop, and Recenter puts it back.
    func testDraggingTheScreenshotMovesItOnTheBackdrop() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        let canvas = app.descendants(matching: .any)["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 15))
        XCTAssertEqual(app.buttons["editor.done"].firstMatch.label, "Back")

        app.buttons["tool.backdrop"].tap()
        let recenter = app.buttons["backdrop.recenter"]
        XCTAssertTrue(recenter.waitForExistence(timeout: 5))
        XCTAssertFalse(recenter.isEnabled, "A new edit starts centered")

        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 70, dy: -60)))
        XCTAssertTrue(recenter.isEnabled, "The drag moved the screenshot off center")
        attachScreenshot("Backdrop moved", app)

        recenter.tap()
        XCTAssertFalse(recenter.isEnabled)

        app.buttons["panel.done"].tap()
        app.buttons["editor.done"].tap()
        XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 10), "Back goes Home")
    }

    /// The v0.1 core loop: open a screenshot, add a gradient backdrop with a shadow, copy, and get a padded PNG.
    func testBackdropThenCopyPutsAPaddedImageOnThePasteboard() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["editor.canvas"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["editor.size"].waitForExistence(timeout: 5))
        attachScreenshot("1 Editor opened", app)

        app.buttons["tool.crop"].tap()
        let done = app.buttons["panel.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertFalse(
            app.staticTexts["Drag on the image to hide something"].exists,
            "The first-run hint is about the bare editor and stays off a tool")
        attachScreenshot("2 Crop panel", app)
        done.tap()

        app.buttons["tool.backdrop"].tap()
        let gradient = app.buttons["gradient.2"]
        XCTAssertTrue(gradient.waitForExistence(timeout: 5))
        attachScreenshot("3 Backdrop panel", app)
        gradient.tap()
        XCTAssertTrue(gradient.isSelected)
        attachScreenshot("4 Third gradient", app)

        let shadow = app.sliders["backdrop.slider.shadow"]
        XCTAssertTrue(shadow.waitForExistence(timeout: 5))
        scrollUntilHittable(shadow, in: app)
        shadow.adjust(toNormalizedSliderPosition: 0.85)
        attachScreenshot("5 Shadow raised", app)

        app.buttons["panel.done"].tap()
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        attachScreenshot("6 Ready to copy", app)

        copy.tap()
        // The confirmation lasts under a second, and app.screenshot() waits for the app to idle and misses it.
        // A screen capture does not wait, so a short burst catches the checkmark and the toast.
        for frame in 1...6 {
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = "7 Copied frame \(frame)"
            attachment.lifetime = .keepAlways
            add(attachment)
            Thread.sleep(forTimeInterval: 0.15)
        }
        XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 10))
        attachScreenshot("8 Back home", app)

        // Read the pasteboard back through the app's own Paste button: a read from the test runner would raise the system paste prompt.
        let paste = app.buttons["home.paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        let size = app.staticTexts["editor.size"]
        XCTAssertTrue(size.waitForExistence(timeout: 10), "Pasting the copied image did not open the editor")
        attachScreenshot("9 Pasted copy", app)
        let width = try XCTUnwrap(
            size.label.replacingOccurrences(of: ",", with: "").split(separator: " ").compactMap { Int($0) }.first,
            "No width in \(size.label)")
        XCTAssertGreaterThan(width, 1179, "The copied image should include the backdrop padding")
    }

    private func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication) {
        var attempts = 0
        while !element.isHittable && attempts < 4 {
            app.scrollViews.firstMatch.swipeUp(velocity: .slow)
            attempts += 1
        }
    }

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
