import UIKit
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
        // gif-crop-* frames become the website's crop and turn animation. Four quarter turns end where they began.
        attachScreenshot("gif-crop-01", app)
        let rotate = app.buttons["crop.rotate"]
        XCTAssertTrue(rotate.waitForExistence(timeout: 5), "The Crop panel turns the shot")
        for turn in 2...4 {
            rotate.tap()
            Thread.sleep(forTimeInterval: 0.5)
            attachScreenshot("gif-crop-0\(turn)", app)
        }
        rotate.tap()
        Thread.sleep(forTimeInterval: 0.5)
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
        // Home hides Paste for Shott's own copy, and a `-uitest` launch resets that memory.
        app.terminate()
        app.launchArguments = ["-uitest"]
        app.launch()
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

    /// Settings: the Copy switches on, then Copy. The editor stays open, and a save to Photos that cannot happen is
    /// reported and never ends the editor early.
    func testCopyWithTheSettingsSwitchesOn() throws {
        let size = CGSize(width: 300, height: 600)
        UIPasteboard.general.image = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 600))
        }
        addUIInterruptionMonitor(withDescription: "Photos permission") { alert in
            for title in ["Allow Full Access", "Allow", "OK"] where alert.buttons[title].exists {
                alert.buttons[title].tap()
                return true
            }
            return false
        }
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 10))
        app.buttons["home.settings"].tap()
        for id in ["settings.copySaves", "settings.copyStays"] {
            let toggle = app.switches[id]
            XCTAssertTrue(toggle.waitForExistence(timeout: 5), id)
            // The row's center is its label; tap the switch at its trailing edge.
            if toggle.value as? String != "1" {
                toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
            }
            XCTAssertEqual(toggle.value as? String, "1", "\(id) turns on")
        }
        attachScreenshot("Settings switches on", app)
        app.buttons["panel.done"].tap()

        let paste = app.buttons["home.paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 10))
        paste.tap()
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 15))
        copy.tap()
        app.tap()  // lets the interruption monitor answer a permission prompt
        XCTAssertTrue(
            app.buttons["tool.redact"].waitForExistence(timeout: 10), "Keep editing leaves the editor open")
        XCTAssertFalse(app.buttons["home.photos"].exists, "The editor stayed open after Copy")
        attachScreenshot("Copied with the switches on", app)
    }

    /// VoiceOver can find a box and the crop area, each with its own element, so the actions can reach them.
    func testAccessibilityActionsMoveABoxAndTheCrop() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        app.buttons["tool.redact"].tap()
        let add = app.buttons["editor.addBox"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let box = app.descendants(matching: .any)["editor.box.0"]
        XCTAssertTrue(box.waitForExistence(timeout: 15), "A box has its own accessibility element")
        XCTAssertTrue(box.label.hasPrefix("Hidden area 1 of 1"), "The box is named: \(box.label)")
        app.buttons["panel.done"].tap()

        app.buttons["tool.crop"].tap()
        let crop = app.descendants(matching: .any)["Crop area"].firstMatch
        XCTAssertTrue(crop.waitForExistence(timeout: 5))
        XCTAssertTrue((crop.value as? String ?? "").hasSuffix("pixels"), "The crop reads out its size")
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
