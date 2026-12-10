import XCTest

@MainActor
final class RedactFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The tray of the Hide tool sits whole above the action row: it is not cut by the screen, and it leaves the
    /// bottom action row clear. The hint is behind the tray's More, and is either absent or entirely inside the screen.
    func testHidePanelKeepsItsLastRowWhole() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("redact"))
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        let fold = app.buttons["dock.fold"]
        XCTAssertTrue(fold.waitForExistence(timeout: 5), "The bottom action row has the Tools button")
        let tray = app.tray
        XCTAssertTrue(tray.waitForExistence(timeout: 5), "The Hide tool shows its tray")
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(window.contains(tray.frame), "The tray is cut off: \(tray.frame)")
        XCTAssertLessThanOrEqual(tray.frame.maxY, fold.frame.minY, "The tray sits above the action row: \(tray.frame)")
        app.expandOptions("redact.more")
        let hint = app.staticTexts["redact.hint"]
        if hint.exists {
            XCTAssertTrue(window.contains(hint.frame), "The hint is cut off: \(hint.frame)")
        }
        XCTAssertTrue(window.contains(copy.frame), "Copy is cut off: \(copy.frame)")
    }

    /// Erased text must be gone from the exported image itself: the copy is pasted back and read with OCR.
    func testErasedLineIsMissingFromTheCopiedImage() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("redact"))
        attachScreenshot("1 Redact panel", app)
        let image = try imageFrame(app)

        // The first bubble of the fixture, "Did the build go out?", spans about y 16-21% and x 5-55% of the image.
        // The Hide tray shows the styles and colors inline, with no options button to open first.
        XCTAssertTrue(app.buttons["export.copy"].isHittable, "Copy stays reachable while the Hide tool is open")
        let erase = app.buttons["redact.style.erase"]
        XCTAssertTrue(erase.waitForExistence(timeout: 5))
        erase.tap()
        drag(app, in: image, from: CGVector(dx: 0.02, dy: 0.155), to: CGVector(dx: 0.62, dy: 0.215))
        XCTAssertTrue(
            app.buttons["redact.delete"].waitForExistence(timeout: 10), "A drag should add a selected redaction")
        attachScreenshot("2 Line erased", app)
        // Issue #17: an erase with no wash is the ground around the box, so its first dot reads as no color.
        let none = app.buttons["redact.tint.gray"].firstMatch
        XCTAssertTrue(none.exists, "Erase keeps its colors inline")
        XCTAssertEqual(none.label, "None", "With Erase the no-tint dot is named None, not Gray")
        XCTAssertTrue(none.isSelected, "A new erase adds no wash")
        attachScreenshot("Erase-none-dot", app)

        XCTAssertTrue(app.closeTool("redact"))
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 15))

        // Home hides Paste for Shott's own copy, and a `-uitest` launch resets that memory.
        app.terminate()
        app.launchArguments = ["-uitest"]
        app.launch()
        let paste = app.buttons["home.paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        let hide = app.buttons["tool.redact"]
        XCTAssertTrue(hide.waitForExistence(timeout: 15), "Pasting the copied image did not open the editor")
        let pasted = try imageFrame(app)

        // A hold opens the menu, and its Copy words reads the words around the finger. On the erased bubble the menu
        // has no Copy words once the look found no word there; before that it reads what is left around it, or says
        // it found nothing.
        let offered = hold(app, in: pasted, at: CGVector(dx: 0.28, dy: 0.185))
        let result = app.descendants(matching: .any)["text.result"]
        let nothing = app.staticTexts["No text or QR code found there."]
        var foundNothing = !offered
        var read: String?
        let deadline = Date().addingTimeInterval(40)
        while read == nil, !foundNothing, Date() < deadline {
            if nothing.exists {
                foundNothing = true
            } else if result.exists {
                read = (result.value as? String)?.lowercased()
            } else {
                usleep(100_000)
            }
        }
        attachScreenshot("3 Erased bubble read back", app)
        XCTAssertTrue(foundNothing || read != nil, "The hold on the erased bubble never finished")
        XCTAssertFalse(read?.contains("build go") ?? false, "The erased line is still readable: \(read ?? "")")

        // The second bubble is still there to read, so the read-back does work on this picture.
        XCTAssertTrue(hold(app, in: pasted, at: CGVector(dx: 0.78, dy: 0.24)), "The menu offers Copy words on a word")
        var kept = ""
        let keptDeadline = Date().addingTimeInterval(40)
        while !kept.contains("live now"), Date() < keptDeadline {
            if result.exists { kept = (result.value as? String)?.lowercased() ?? "" }
            usleep(200_000)
        }
        XCTAssertTrue(kept.contains("live now"), "OCR should still read the other lines: \(kept)")
    }

    /// With no tool open, a drag on the image hides that area. The picked box fills the dock's tray with everything
    /// inline: a switch for what it hides (a tap flips Text and Area), the four styles, and only what the style takes
    /// (colors, or the block size of Pixelate). A blur's strength is behind the tray's More. Nothing opens or closes.
    func testDragOnTheImageAddsABoxThatSwitchesMode() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        attachScreenshot("1 Editor", app)
        let image = try imageFrame(app)

        drag(app, in: image, from: CGVector(dx: 0.02, dy: 0.155), to: CGVector(dx: 0.62, dy: 0.215))
        let scope = app.buttons["redact.scope"]
        let barShown = scope.waitForExistence(timeout: 10)
        if !barShown { attachScreenshot("2 After the drag (no bar)", app) }
        XCTAssertTrue(barShown, "A drag on the image should add a picked box")
        XCTAssertEqual(scope.value as? String, "Text", "New boxes hide the text in them")
        XCTAssertFalse(app.buttons["redact.options"].exists, "The tray has no options button")
        let blur = app.buttons["redact.style.blur"]
        XCTAssertTrue(blur.exists, "The styles are inline")
        XCTAssertTrue(blur.isSelected, "New boxes blur")
        let gray = app.buttons["redact.tint.gray"]
        XCTAssertTrue(gray.isSelected, "New boxes are gray")
        let black = app.buttons["redact.tint.ink"]
        XCTAssertTrue(black.exists, "The colors are inline")
        let strength = app.sliders["redact.strength"]
        XCTAssertFalse(strength.exists, "A blur's strength waits behind the tray's More")
        attachScreenshot("2 Box drawn", app)

        black.tap()
        XCTAssertTrue(black.isSelected, "A tap on a color recolors the box")
        attachScreenshot("2 Box colors", app)

        black.press(forDuration: 1)
        let teal = app.buttons["redact.color.#2CF5E4"]
        XCTAssertTrue(teal.waitForExistence(timeout: 5), "A hold on a color opens more colors")
        attachScreenshot("2 Box more colors", app)
        teal.tap()
        XCTAssertFalse(teal.waitForExistence(timeout: 1), "Picking a color closes the fuller set")
        XCTAssertTrue(app.buttons["redact.tint.#2CF5E4"].isSelected, "Any of the colors recolors the box")
        gray.tap()
        XCTAssertTrue(gray.isSelected)
        app.expandOptions("redact.more")
        XCTAssertTrue(strength.waitForExistence(timeout: 5), "Blur offers a strength behind More")
        strength.adjust(toNormalizedSliderPosition: 0.2)
        XCTAssertTrue(strength.exists, "The tray stays while its strength slider is dragged")
        XCTAssertTrue(app.buttons["redact.delete"].exists, "The box stays picked while its strength is set")
        app.collapseOptions("redact.more")
        XCTAssertTrue(scope.waitForExistence(timeout: 5), "The first two rows come back")

        scope.tap()
        XCTAssertEqual(scope.value as? String, "Area", "A tap flips the box to cover its whole area")
        attachScreenshot("3 Box blurred", app)
        scope.tap()
        // Back to Text reads the words in the box again before the box changes.
        let backToText = expectation(for: NSPredicate(format: "value == %@", "Text"), evaluatedWith: scope)
        wait(for: [backToText], timeout: 10)
        scope.tap()
        XCTAssertEqual(scope.value as? String, "Area")

        app.buttons["redact.style.pixelate"].tap()
        XCTAssertTrue(app.buttons["redact.style.pixelate"].isSelected, "The picked box should switch to Pixelate")
        XCTAssertFalse(gray.exists, "Pixelate has no color")
        XCTAssertTrue(strength.exists, "Pixelate has a block size")
        attachScreenshot("3 Box pixelated", app)

        app.buttons["redact.style.solid"].tap()
        XCTAssertTrue(app.buttons["redact.style.solid"].isSelected, "The picked box should switch to Redact")
        XCTAssertTrue(gray.exists, "Redact has colors")
        XCTAssertFalse(strength.exists, "Redact has nothing to tune")
        attachScreenshot("3 Box redacted", app)

        XCTAssertTrue(app.buttons["redact.delete"].exists, "With a box picked, its tray offers Delete")
        XCTAssertTrue(app.anyElement("editor.box.0").exists, "The box is one of the picture's elements")

        // A tap on the tool of the picked box lets go of it, so its tray is at rest. A second tap opens Hide, which
        // keeps the last choices: the style and the scope the box had.
        app.buttons["tool.redact"].tap()
        XCTAssertTrue(
            app.buttons["redact.delete"].waitForNonExistence(timeout: 5), "A tap on its tool lets go of the box")
        XCTAssertTrue(app.openTool("redact"))
        XCTAssertTrue(app.buttons["redact.style.solid"].isSelected, "The Hide tool keeps the last style")
        XCTAssertEqual(scope.value as? String, "Area", "The Hide tool keeps the last scope")
        attachScreenshot("4 Redact panel", app)
        app.expandOptions("redact.more")
        XCTAssertTrue(app.buttons["editor.addBox"].waitForExistence(timeout: 5), "The Hide tray adds a box")
        app.buttons["editor.addBox"].tap()
        XCTAssertTrue(
            app.buttons["redact.delete"].waitForExistence(timeout: 10), "Add a box makes a picked box")
        attachScreenshot("5 Box added from the panel", app)
        app.buttons["redact.delete"].tap()
        XCTAssertTrue(app.anyElement("editor.box.1").waitForNonExistence(timeout: 5), "Delete on the box removes it")
        XCTAssertTrue(app.anyElement("editor.box.0").exists, "The first box stays")
    }

    /// Issue #20: zoomed in, a drag must still draw a box, not only pan the picture.
    func testDragOnTheZoomedImageAddsABox() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        // Read before zooming: points near the middle stay on the image at any zoom.
        let image = try imageFrame(app)
        let canvas = app.descendants(matching: .any)["editor.canvas"].firstMatch
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: image.midX, dy: image.midY)).doubleTap()
        let zoomed = expectation(for: NSPredicate(format: "value == %@", "Zoomed 2 times"), evaluatedWith: canvas)
        wait(for: [zoomed], timeout: 5)
        let scope = app.buttons["redact.scope"]
        XCTAssertFalse(scope.exists, "The double tap only zooms")

        drag(app, in: image, from: CGVector(dx: 0.25, dy: 0.42), to: CGVector(dx: 0.75, dy: 0.58))
        let barShown = scope.waitForExistence(timeout: 10)
        attachScreenshot("Box drawn while zoomed", app)
        XCTAssertTrue(barShown, "A drag on the zoomed image should add a picked box")
        XCTAssertEqual(canvas.value as? String, "Zoomed 2 times", "Drawing keeps the zoom")
    }

    /// The two-finger pan must not take the pinch from the zoom, and a box still draws after it.
    func testAPinchZoomsAndADragStillDrawsABox() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        let image = try imageFrame(app)
        let canvas = app.descendants(matching: .any)["editor.canvas"].firstMatch
        canvas.pinch(withScale: 2.5, velocity: 2)
        let zoomed = expectation(for: NSPredicate(format: "value BEGINSWITH %@", "Zoomed"), evaluatedWith: canvas)
        wait(for: [zoomed], timeout: 5)

        drag(app, in: image, from: CGVector(dx: 0.25, dy: 0.42), to: CGVector(dx: 0.75, dy: 0.58))
        let barShown = app.buttons["redact.scope"].waitForExistence(timeout: 10)
        attachScreenshot("Box drawn after a pinch", app)
        XCTAssertTrue(barShown, "A drag after a pinch should add a picked box")
    }

    /// X23: a pinch copies no words and opens no menu. The first finger of a pinch must not arm the hold.
    func testAPinchCopiesNoText() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        let canvas = app.descendants(matching: .any)["editor.canvas"].firstMatch
        canvas.pinch(withScale: 2, velocity: 0.5)
        let zoomed = expectation(for: NSPredicate(format: "value BEGINSWITH %@", "Zoomed"), evaluatedWith: canvas)
        wait(for: [zoomed], timeout: 5)
        // The hold waits half a second, so look for a little longer than that after the fingers lift.
        let menu = app.descendants(matching: .any)["editor.holdMenu"]
        XCTAssertFalse(menu.waitForExistence(timeout: 2), "A pinch must not open the hold menu")
        let copied = app.descendants(matching: .any)["text.result"]
        XCTAssertFalse(copied.exists, "A pinch must not copy the words under a finger")
    }

    /// The dock is not part of the zoomable picture: two quick taps on its tray must not zoom.
    func testDoubleTapOnTheTrayDoesNotZoom() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        let image = try imageFrame(app)
        drag(app, in: image, from: CGVector(dx: 0.02, dy: 0.155), to: CGVector(dx: 0.62, dy: 0.215))
        XCTAssertTrue(app.buttons["redact.scope"].waitForExistence(timeout: 10))

        let canvas = app.descendants(matching: .any)["editor.canvas"].firstMatch
        let zoomed = expectation(for: NSPredicate(format: "value BEGINSWITH %@", "Zoomed"), evaluatedWith: canvas)
        zoomed.isInverted = true
        app.buttons["redact.style.blur"].doubleTap()
        wait(for: [zoomed], timeout: 2)
        attachScreenshot("Bar double tap", app)
        XCTAssertTrue(app.buttons["redact.scope"].exists, "The box stays picked")
        XCTAssertTrue(app.buttons["redact.delete"].exists, "Nothing in the tray let go of it")
    }

    /// Issue #20: the dock covers the lower part of the picture, and a box that would sit under it must not be lost
    /// there. A drag that ends low on the picture makes a box that reaches under the dock, and the picture moves up
    /// until the whole box is in view above the tray.
    func testAPickedBoxStaysAboveTheDock() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        let image = try imageFrame(app)
        attachScreenshot("Box before", app)
        // Starts in the upper half, above the dock, and ends low on the picture, where the dock lies over it.
        drag(app, in: image, from: CGVector(dx: 0.1, dy: 0.5), to: CGVector(dx: 0.9, dy: 0.88))
        XCTAssertTrue(app.buttons["redact.scope"].waitForExistence(timeout: 10), "The drag adds a picked box")
        let box = app.anyElement("editor.box.0")
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        let tray = app.tray
        // The picture moves up with an animation, so the box is read once it is clear of the tray.
        let deadline = Date().addingTimeInterval(5)
        while box.frame.maxY > tray.frame.minY, Date() < deadline { usleep(100_000) }
        attachScreenshot("Box lifted above the dock", app)
        XCTAssertLessThanOrEqual(
            box.frame.maxY, tray.frame.minY, "The picked box is in view above the dock: \(box.frame) \(tray.frame)")
        XCTAssertTrue(app.buttons["redact.scope"].exists, "The box stays picked while the picture moves")
    }

    /// A screenshot with an email opens with the email already hidden, as one step Undo takes back.
    func testPrivateDetailsAreHiddenWhenAScreenshotOpens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-fixturePrivate", "-uitest"]
        app.launch()

        let toast = app.staticTexts["Hid 1 private detail"]
        XCTAssertTrue(toast.waitForExistence(timeout: 40), "Opening should hide the email")
        // The store slide is this capture, so wait until the toast has finished sliding in.
        var frame = toast.frame
        for _ in 0..<10 {
            Thread.sleep(forTimeInterval: 0.15)
            if toast.frame == frame { break }
            frame = toast.frame
        }
        attachScreenshot("2 Auto hidden", app)
        let undo = app.buttons["editor.undo"]
        XCTAssertTrue(undo.isEnabled, "Auto-hide is one undo step")
        undo.tap()
        XCTAssertFalse(undo.isEnabled, "Undo takes the hidden detail back")

        XCTAssertTrue(app.openTool("redact"))
        let find = app.buttons["redact.auto"]
        XCTAssertTrue(find.waitForExistence(timeout: 5), "The Hide tray offers Find private")
        find.tap()
        XCTAssertTrue(toast.waitForExistence(timeout: 40), "Find private hides the email again")
    }

    /// A hold on the image opens the menu at the finger, and its Copy words reads the words under the finger and puts
    /// them on the clipboard. No tool is open.
    func testHoldingABubbleCopiesItsText() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        let image = try imageFrame(app)

        // The second bubble, "Yes, it's live now.", spans about y 22-26% and x 53-95% of the image.
        XCTAssertTrue(hold(app, in: image, at: CGVector(dx: 0.78, dy: 0.24)), "The menu offers Copy words on a word")
        let recognized = try recognizedText(app)
        attachScreenshot("2 Text copied", app)
        XCTAssertTrue(recognized.contains("live now"), "The held bubble should be read: \(recognized)")
        XCTAssertFalse(recognized.contains("ship it"), "Only the words near the finger should be read: \(recognized)")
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

    /// Holds a finger still on the image, then taps Copy words in the menu the hold opens. The point is a fraction of
    /// the image, from its top-left corner. False when the menu had no Copy words: the hold was not on words.
    @discardableResult
    private func hold(_ app: XCUIApplication, in image: CGRect, at fraction: CGVector) -> Bool {
        let offset = CGVector(dx: image.minX + fraction.dx * image.width, dy: image.minY + fraction.dy * image.height)
        return app.holdAndCopyWords(at: app.coordinate(withNormalizedOffset: .zero).withOffset(offset))
    }

    /// Vision takes a few seconds on a CI simulator, so the result bar gets a long wait.
    private func recognizedText(_ app: XCUIApplication) throws -> String {
        let result = app.descendants(matching: .any)["text.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 40), "Copy words copied no text")
        return try XCTUnwrap(result.value as? String).lowercased()
    }

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
