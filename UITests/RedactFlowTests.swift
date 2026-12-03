import XCTest

@MainActor
final class RedactFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Erased text must be gone from the exported image itself: the copy is pasted back and read with OCR.
    func testErasedLineIsMissingFromTheCopiedImage() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        let redact = app.buttons["tool.redact"]
        XCTAssertTrue(redact.waitForExistence(timeout: 15))
        redact.tap()
        attachScreenshot("1 Redact panel", app)
        let image = try imageFrame(app)

        // The first bubble of the fixture, "Did the build go out?", spans about y 16-21% and x 5-55% of the image.
        // The Hide panel keeps the style behind one row, so it does not repeat the box's bar.
        XCTAssertFalse(app.buttons["redact.style.erase"].exists, "The styles start closed in the Hide panel")
        XCTAssertTrue(app.buttons["redact.copy"].exists, "Copy stays reachable while the Hide panel is open")
        app.buttons["redact.panelOptions"].tap()
        let erase = app.buttons["redact.style.erase"]
        XCTAssertTrue(erase.waitForExistence(timeout: 5))
        erase.tap()
        drag(app, in: image, from: CGVector(dx: 0.02, dy: 0.155), to: CGVector(dx: 0.62, dy: 0.215))
        XCTAssertTrue(
            app.buttons["redact.delete"].waitForExistence(timeout: 10), "A drag should add a selected redaction")
        attachScreenshot("2 Line erased", app)

        app.buttons["panel.done"].tap()
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 15))

        let paste = app.buttons["home.paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        let text = app.buttons["tool.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 15), "Pasting the copied image did not open the editor")
        text.tap()
        let copyAll = app.buttons["text.copyAll"]
        XCTAssertTrue(copyAll.waitForExistence(timeout: 5))
        copyAll.tap()

        let recognized = try recognizedText(app)
        attachScreenshot("3 Copied image read back", app)
        XCTAssertTrue(recognized.contains("live now"), "OCR should still read the other lines: \(recognized)")
        XCTAssertFalse(recognized.contains("build go out"), "The erased line is still readable: \(recognized)")
    }

    /// With no panel open, a drag on the image hides that area. The picked box gets a bar next to it: the switch for
    /// what it hides (text or the whole area), and one button that opens how (style, color, strength).
    func testDragOnTheImageAddsABoxThatSwitchesMode() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        attachScreenshot("1 Editor", app)
        let image = try imageFrame(app)

        drag(app, in: image, from: CGVector(dx: 0.02, dy: 0.155), to: CGVector(dx: 0.62, dy: 0.215))
        let options = app.buttons["redact.options"]
        let barShown = options.waitForExistence(timeout: 10)
        if !barShown { attachScreenshot("2 After the drag (no bar)", app) }
        XCTAssertTrue(barShown, "A drag on the image should add a picked box")
        XCTAssertTrue(app.buttons["redact.scope.text"].isSelected, "New boxes hide the text in them")
        XCTAssertEqual(options.value as? String, "Blur, Gray", "New boxes blur, under a gray bar")
        let blur = app.buttons["redact.style.blur"]
        XCTAssertFalse(blur.exists, "The styles wait behind the options button")
        attachScreenshot("2 Box drawn", app)

        options.tap()
        XCTAssertTrue(blur.waitForExistence(timeout: 5), "A tap on the options button shows the styles")
        XCTAssertTrue(blur.isSelected)
        let black = app.buttons["redact.tint.ink"]
        XCTAssertTrue(black.exists, "The options show the colors")
        XCTAssertTrue(app.sliders["redact.strength"].exists, "Blur offers a strength next to the box")
        black.tap()
        XCTAssertEqual(options.value as? String, "Blur, Black", "A tap on a color recolors the box")
        attachScreenshot("2 Box colors", app)

        black.press(forDuration: 1)
        let teal = app.buttons["redact.color.#2CF5E4"]
        XCTAssertTrue(teal.waitForExistence(timeout: 5), "A hold on a color opens more colors")
        teal.tap()
        XCTAssertEqual(options.value as? String, "Blur, Bright teal", "Any of the colors recolors the box")
        attachScreenshot("2 Box more colors", app)
        options.tap()
        XCTAssertFalse(teal.waitForExistence(timeout: 1), "A tap on the options button closes the colors")
        options.tap()
        let gray = app.buttons["redact.tint.gray"]
        XCTAssertTrue(gray.waitForExistence(timeout: 5))
        gray.tap()
        XCTAssertEqual(options.value as? String, "Blur, Gray")
        let strength = app.sliders["redact.strength"]
        strength.adjust(toNormalizedSliderPosition: 0.2)
        XCTAssertTrue(strength.exists, "The bar stays while its strength slider is dragged")

        app.buttons["redact.scope.area"].tap()
        XCTAssertTrue(app.buttons["redact.scope.area"].isSelected, "The picked box should cover its whole area")
        attachScreenshot("3 Box blurred", app)

        app.buttons["redact.style.pixelate"].tap()
        XCTAssertTrue(app.buttons["redact.style.pixelate"].isSelected, "The picked box should switch to Pixelate")
        XCTAssertEqual(options.value as? String, "Pixelate", "Pixelate has no color")
        attachScreenshot("3 Box pixelated", app)

        XCTAssertTrue(app.buttons["redact.delete"].exists, "With a box picked, its bar offers Delete")

        app.buttons["tool.redact"].tap()
        XCTAssertTrue(app.buttons["panel.done"].waitForExistence(timeout: 5))
        let panelOptions = app.buttons["redact.panelOptions"]
        XCTAssertEqual(panelOptions.value as? String, "Pixelate", "The Hide panel shows the picked box's style")
        panelOptions.tap()
        XCTAssertTrue(app.buttons["redact.style.pixelate"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["redact.style.pixelate"].isSelected)
        attachScreenshot("4 Redact panel", app)
        app.buttons["redact.delete"].tap()
        XCTAssertTrue(app.buttons["editor.addBox"].waitForExistence(timeout: 5), "The Hide panel adds a box")
        app.buttons["editor.addBox"].tap()
        XCTAssertTrue(
            app.buttons["redact.delete"].waitForExistence(timeout: 10), "Add a box makes a picked box")
        attachScreenshot("5 Box added from the panel", app)
        app.buttons["panel.done"].tap()
        XCTAssertTrue(app.buttons["redact.delete"].waitForExistence(timeout: 5))
        app.buttons["redact.delete"].tap()
        XCTAssertFalse(app.buttons["redact.options"].exists, "Delete on the box removes it")
    }

    /// A screenshot with an email opens with the email already hidden, as one step Undo takes back.
    func testPrivateDetailsAreHiddenWhenAScreenshotOpens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-fixturePrivate", "-uitest"]
        app.launch()

        let toast = app.staticTexts["Hid 1 private detail"]
        XCTAssertTrue(toast.waitForExistence(timeout: 40), "Opening should hide the email")
        attachScreenshot("2 Auto hidden", app)
        let undo = app.buttons["editor.undo"]
        XCTAssertTrue(undo.isEnabled, "Auto-hide is one undo step")
        undo.tap()
        XCTAssertFalse(undo.isEnabled, "Undo takes the hidden detail back")

        let wand = app.buttons["editor.autoHide"]
        XCTAssertTrue(wand.exists, "The bar offers auto-hide again")
        wand.tap()
        XCTAssertTrue(toast.waitForExistence(timeout: 40), "The wand hides the email again")
    }

    /// The Text tool reads the dragged area and puts the text on the clipboard.
    func testDraggingOverABubbleCopiesItsText() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        let text = app.buttons["tool.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 15))
        text.tap()
        attachScreenshot("1 Text panel", app)
        let image = try imageFrame(app)

        // The second bubble, "Yes, it's live now.", spans about y 22-26% and x 34-95% of the image.
        drag(app, in: image, from: CGVector(dx: 0.30, dy: 0.212), to: CGVector(dx: 0.98, dy: 0.268))
        let recognized = try recognizedText(app)
        attachScreenshot("2 Text copied", app)
        XCTAssertTrue(recognized.contains("live now"), "The dragged bubble should be read: \(recognized)")
        XCTAssertFalse(recognized.contains("ship it"), "Only the dragged area should be read: \(recognized)")
    }

    /// The frame of the displayed image, in screen points. The accessibility element on the canvas can be the image
    /// or the whole canvas. In the canvas the fixture is fitted with the editor's 24 point margin.
    private func imageFrame(_ app: XCUIApplication) throws -> CGRect {
        let predicate = NSPredicate(
            format: "identifier == %@ OR label BEGINSWITH %@ OR label == %@ OR identifier == %@",
            "editor.selection", "Drag to ", "Edited screenshot", "editor.canvas")
        let element = app.descendants(matching: .any).matching(predicate).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 5), "The canvas offers no selection area")
        let frame = element.frame
        let fixture = CGSize(width: 1179, height: 2556)
        if abs(frame.width / frame.height - fixture.width / fixture.height) < 0.02 { return frame }
        let scale = min((frame.width - 48) / fixture.width, (frame.height - 48) / fixture.height)
        let size = CGSize(width: fixture.width * scale, height: fixture.height * scale)
        return CGRect(
            x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height)
    }

    /// Drags across the image. Both points are fractions of the image, from its top-left corner.
    private func drag(_ app: XCUIApplication, in image: CGRect, from start: CGVector, to end: CGVector) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        func point(_ fraction: CGVector) -> XCUICoordinate {
            origin.withOffset(
                CGVector(dx: image.minX + fraction.dx * image.width, dy: image.minY + fraction.dy * image.height))
        }
        point(start).press(forDuration: 0.2, thenDragTo: point(end))
    }

    /// Vision takes a few seconds on a CI simulator, so the result bar gets a long wait.
    private func recognizedText(_ app: XCUIApplication) throws -> String {
        let result = app.descendants(matching: .any)["text.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 40), "The Text tool showed no result")
        return try XCTUnwrap(result.value as? String).lowercased()
    }

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
