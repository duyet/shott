import XCTest

@MainActor
final class OneThumbTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "The iPad pass runs IPadTests")
    }

    /// The title of the fixture, "Messages": 100 point bold letters at x 60-about 500 and y 210-350 of its 1179 by 2556
    /// pixels (App/Home/SampleScreenshot.swift), alone in the upper part of the picture and well above the dock.
    private static let titleWord = CGVector(dx: 0.22, dy: 0.11)

    private func launch(_ appearance: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-fixturePrivate", "-uitest", "-dockAtRest", "-appearance", appearance]
        app.launch()
        return app
    }

    func testTheDockStartsFoldedAndTheCanvasMakesRoom() {
        for appearance in ["light", "dark"] {
            let app = launch(appearance)
            let suffix = appearance == "dark" ? " dark" : ""
            let canvas = app.anyElement("editor.canvas")
            XCTAssertTrue(canvas.waitForExistence(timeout: 15), appearance)

            XCTAssertTrue(app.buttons["tool.redact"].waitForNonExistence(timeout: 5), "The dock starts folded")
            XCTAssertFalse(app.buttons["tool.redact"].exists, "No tool shows at rest")
            XCTAssertTrue(app.buttons["export.copy"].isHittable, "Copy is on screen at rest")
            XCTAssertTrue(app.buttons["editor.done"].isHittable, "Back is on screen at rest")
            let folded = settledFrame(of: canvas)
            attachScreenshot("OneThumb-rest\(suffix)", app)

            // One export capsule: Copy, and a chevron holding Share and Save to Photos.
            XCTAssertTrue(app.buttons["export.menu"].waitUntilHittable(), "The export control holds the rest")
            attachScreenshot("OneThumb-export-group\(suffix)", app)
            let expand = app.buttons["dock.expand"]
            XCTAssertTrue(expand.isHittable, "Folded, the action row offers the tools")
            attachScreenshot("OneThumb-folded\(suffix)", app)
            expand.tap()
            XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 5), "Tools shows the dock")
            assertMadeRoom(app, folded, "Tools", appearance)
            let fold = app.buttons["dock.fold"]
            XCTAssertTrue(fold.waitForExistence(timeout: 5), "With the dock up the same button folds it")
            fold.tap()
            XCTAssertTrue(app.buttons["tool.redact"].waitForNonExistence(timeout: 5), "Tools folds the dock")
            assertSame(settledFrame(of: canvas), folded, "Folding the dock", appearance)

            app.tapMargin()
            XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 5), "A tap on the page shows the dock")
            XCTAssertTrue(app.buttons["tool.redact"].isHittable)
            XCTAssertTrue(app.tray.exists, "The dock has its tray")
            assertMadeRoom(app, folded, "The dock", appearance)
            attachScreenshot("OneThumb-ready\(suffix)", app)

            app.tapMargin()
            XCTAssertTrue(app.buttons["tool.redact"].waitForNonExistence(timeout: 5), "Another tap folds the dock")
            assertSame(settledFrame(of: canvas), folded, "Another tap folding the dock", appearance)

            app.tapMargin()
            XCTAssertTrue(app.openTool("redact"), "A tap on a tool opens it")
            assertMadeRoom(app, folded, "A tool", appearance)
            XCTAssertTrue(app.closeTool("redact"), "A tap on the open tool puts it away")
            app.terminate()
        }
    }

    /// A tap on a word hides it at once as one text box, picks it so the tray shows its options, and is one undo
    /// step. The words come from a look that runs after the editor opens, so the tap waits until the tray's line says
    /// the words are found (it reads "Tap a word to hide it" then). The tap is made once: if it folds the dock
    /// instead of hiding the word, that is a failure and not a reason to try again.
    func testATapOnAWordHidesItAsOneUndoStep() {
        for appearance in ["light", "dark"] {
            let app = launch(appearance)
            let suffix = appearance == "dark" ? " dark" : ""
            let canvas = app.anyElement("editor.canvas")
            XCTAssertTrue(canvas.waitForExistence(timeout: 15), appearance)
            app.tapMargin()
            XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 5), "A tap on the page shows the dock")
            waitForWords(app)
            let before = boxCount(app)
            XCTAssertEqual(before, 1, "The email opened hidden: \(before) boxes")

            tapTitleWord(app)
            XCTAssertEqual(
                boxCountReaching(before + 1, in: app), before + 1, "One tap on a word adds exactly one box")
            XCTAssertTrue(app.buttons["redact.delete"].exists, "The tray shows the new box's options")
            XCTAssertTrue(app.buttons["editor.undo"].isEnabled, "The hidden word is a step Undo can take back")
            attachScreenshot("OneThumb-word-tapped\(suffix)", app)

            app.buttons["editor.undo"].tap()
            XCTAssertEqual(boxCountReaching(before, in: app), before, "One Undo takes the word's box away")
            XCTAssertTrue(app.anyElement("editor.box.0").exists, "The email's box stays")
            app.terminate()
        }
    }

    func testAHoldOpensTheMenuAtTheFinger() {
        for appearance in ["light", "dark"] {
            let app = launch(appearance)
            let suffix = appearance == "dark" ? " dark" : ""
            let canvas = app.anyElement("editor.canvas")
            XCTAssertTrue(canvas.waitForExistence(timeout: 15), appearance)
            let menu = app.anyElement("editor.holdMenu")
            let spot = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))

            spot.press(forDuration: 1.0)
            XCTAssertTrue(menu.waitForExistence(timeout: 5), "A hold on the picture opens the menu")
            for item in ["arrow", "text", "pen", "hideArea", "crop"] {
                XCTAssertTrue(app.buttons["hold.\(item)"].exists, "The menu offers \(item)")
            }
            XCTAssertTrue(app.windows.firstMatch.frame.contains(menu.frame), "The menu is whole on screen")
            attachScreenshot("OneThumb-hold-menu\(suffix)", app)

            app.tapMargin()
            XCTAssertTrue(menu.waitForNonExistence(timeout: 5), "A tap outside puts the menu away")
            XCTAssertFalse(app.anyElement("editor.arrow.0").exists, "Putting the menu away changes nothing")

            spot.press(forDuration: 1.0)
            XCTAssertTrue(app.buttons["hold.arrow"].waitForExistence(timeout: 5), "A second hold opens it again")
            app.buttons["hold.arrow"].tap()
            XCTAssertTrue(app.anyElement("editor.arrow.0").waitForExistence(timeout: 10), "Arrow adds an arrow there")
            XCTAssertTrue(menu.waitForNonExistence(timeout: 5), "A pick puts the menu away")
            XCTAssertTrue(app.buttons["arrow.delete"].waitForExistence(timeout: 5), "The tray shows its options")
            app.buttons["editor.undo"].tap()
            XCTAssertTrue(app.anyElement("editor.arrow.0").waitForNonExistence(timeout: 5), "It is one undo step")
            app.terminate()
        }
    }

    /// TestFlight report #50: a hold on a mark offers Bring to front and Send to back, each only when it changes the
    /// order. An arrow and a note: notes stack over arrows until one is moved.
    func testAHoldOnAMarkBringsItToTheFrontOrSendsItBack() {
        let app = launch("light")
        let canvas = app.anyElement("editor.canvas")
        XCTAssertTrue(canvas.waitForExistence(timeout: 15))
        let menu = app.anyElement("editor.holdMenu")
        let front = app.buttons["hold.bringToFront"]
        let back = app.buttons["hold.sendToBack"]
        // Apart, so each hold lands on one mark: the arrow's tail runs down and to the left of its head.
        let arrowHead = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.15))
        let noteSpot = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.3))

        arrowHead.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["hold.arrow"].waitForExistence(timeout: 5), "A hold opens the menu")
        XCTAssertFalse(front.exists || back.exists, "Bare picture has no order to change")
        app.buttons["hold.arrow"].tap()
        XCTAssertTrue(app.anyElement("editor.arrow.0").waitForExistence(timeout: 10), "Arrow adds an arrow")
        app.tapMargin()

        noteSpot.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["hold.text"].waitForExistence(timeout: 5))
        app.buttons["hold.text"].tap()
        app.finishTyping()
        XCTAssertTrue(app.closeTool("text"), "Text puts away")
        XCTAssertTrue(app.anyElement("editor.note.0").waitForExistence(timeout: 5), "Text adds a note")

        arrowHead.press(forDuration: 1.0)
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "A hold on the arrow opens the menu")
        XCTAssertTrue(front.exists, "The arrow is under the note, so it can come to the front")
        XCTAssertFalse(back.exists, "It is at the back already")
        app.tapMargin()
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5))

        noteSpot.press(forDuration: 1.0)
        XCTAssertTrue(back.waitForExistence(timeout: 5), "The note is on top, so it can go to the back")
        XCTAssertFalse(front.exists, "It is on top already")
        attachScreenshot("OneThumb-hold-mark-order", app)
        back.tap()
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5), "A pick puts the menu away")

        noteSpot.press(forDuration: 1.0)
        XCTAssertTrue(front.waitForExistence(timeout: 5), "The note went to the back")
        XCTAssertFalse(back.exists)
        app.tapMargin()
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5))

        app.buttons["editor.undo"].tap()
        noteSpot.press(forDuration: 1.0)
        XCTAssertTrue(back.waitForExistence(timeout: 5), "One undo puts the note on top again")
        XCTAssertFalse(front.exists)
        app.terminate()
    }

    /// TestFlight report #50: once an arrow is brought to the front over a note, a drag where they overlap moves the
    /// arrow drawn on top, not the note under it.
    func testADragOnTheOverlapMovesTheMarkBroughtToTheFront() {
        let app = launch("light")
        let canvas = app.anyElement("editor.canvas")
        XCTAssertTrue(canvas.waitForExistence(timeout: 15))
        let front = app.buttons["hold.bringToFront"]
        // The arrow Arrow adds runs from down and to the left of its head up to it; the note goes on its middle.
        let arrowHead = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.15))
        let overlap = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.19, dy: 0.2))

        arrowHead.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["hold.arrow"].waitForExistence(timeout: 5), "A hold opens the menu")
        app.buttons["hold.arrow"].tap()
        let arrow = app.anyElement("editor.arrow.0")
        XCTAssertTrue(arrow.waitForExistence(timeout: 10), "Arrow adds an arrow")
        app.tapMargin()

        overlap.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["hold.text"].waitForExistence(timeout: 5), "A hold on the arrow opens the menu")
        app.buttons["hold.text"].tap()
        app.finishTyping()
        XCTAssertTrue(app.closeTool("text"), "Text puts away")
        let note = app.anyElement("editor.note.0")
        XCTAssertTrue(note.waitForExistence(timeout: 5), "Text adds a note on the arrow")

        arrowHead.press(forDuration: 1.0)
        XCTAssertTrue(front.waitForExistence(timeout: 5), "The arrow is under the note, so it can come to the front")
        front.tap()
        XCTAssertTrue(front.waitForNonExistence(timeout: 5), "A pick puts the menu away")

        // In the picture's own coordinates, since the dock can re-fit the picture as a mark is picked.
        func onPicture(_ element: XCUIElement) -> CGRect {
            let frame = settledFrame(of: element)
            let picture = settledFrame(of: canvas)
            return CGRect(
                x: (frame.minX - picture.minX) / picture.width,
                y: (frame.minY - picture.minY) / picture.height,
                width: frame.width / picture.width,
                height: frame.height / picture.height)
        }
        let arrowBefore = onPicture(arrow)
        let noteBefore = onPicture(note)
        overlap.press(forDuration: 0.2, thenDragTo: overlap.withOffset(CGVector(dx: 0, dy: 60)))
        let arrowAfter = onPicture(arrow)
        let noteAfter = onPicture(note)
        attachScreenshot("OneThumb-drag-front-mark", app)
        XCTAssertGreaterThan(
            arrowAfter.midY - arrowBefore.midY, 0.06, "The arrow on top moved: \(arrowBefore) to \(arrowAfter)")
        let dx = noteAfter.midX - noteBefore.midX
        let dy = noteAfter.midY - noteBefore.midY
        XCTAssertLessThan(
            (dx * dx + dy * dy).squareRoot(), 0.03, "The note under the arrow moved: \(noteBefore) to \(noteAfter)")
        app.terminate()
    }

    func testEachToolsTrayOnTheDock() {
        for appearance in ["light", "dark"] {
            let app = launch(appearance)
            let suffix = appearance == "dark" ? " dark" : ""
            XCTAssertTrue(app.anyElement("editor.canvas").waitForExistence(timeout: 15), appearance)
            app.tapMargin()
            XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 5), "A tap on the page shows the dock")
            waitForWords(app)

            XCTAssertTrue(app.openTool("redact"))
            tapTitleWord(app)
            XCTAssertTrue(app.buttons["redact.delete"].waitForExistence(timeout: 5), "The tapped word is a picked box")
            attachScreenshot("OneThumb-hide\(suffix)", app)
            XCTAssertTrue(app.closeTool("redact"))

            XCTAssertTrue(app.openTool("arrow"))
            let surface = app.anyElement("editor.arrowSurface")
            XCTAssertTrue(surface.waitForExistence(timeout: 5), "The Arrow tool offers the picture to draw on")
            drag(app, in: surface.frame, from: CGVector(dx: 0.2, dy: 0.42), to: CGVector(dx: 0.62, dy: 0.28))
            XCTAssertTrue(app.anyElement("editor.arrow.0").waitForExistence(timeout: 10), "A drag draws an arrow")
            attachScreenshot("OneThumb-arrow\(suffix)", app)
            XCTAssertTrue(app.closeTool("arrow"))

            XCTAssertTrue(app.openTool("backdrop"))
            XCTAssertTrue(app.buttons["gradient.0"].waitForExistence(timeout: 5), "The tray shows the swatches")
            XCTAssertTrue(app.anyElement("backdrop.choices").exists, "Every backdrop is in one row")
            XCTAssertTrue(app.buttons["gradient.0"].waitUntilHittable(), "A backdrop is one tap, with no More")
            XCTAssertLessThan(
                app.buttons["wallpaper.meadow"].frame.minX, app.buttons["gradient.0"].frame.minX,
                "The pictures come before the colors (issue #51)")
            XCTAssertTrue(app.sliders["backdrop.slider.padding"].isHittable, "Size is in view, with no More")
            attachScreenshot("OneThumb-backdrop\(suffix)", app)
            XCTAssertTrue(app.closeTool("backdrop"))

            app.anyElement("editor.canvas").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.012)).tap()
            XCTAssertTrue(
                app.buttons["tool.backdrop"].waitUntilSelected(timeout: 5), "A tap on the backdrop opens Backdrop")
            XCTAssertTrue(app.closeTool("backdrop"))

            let size = app.staticTexts["editor.size"].label
            XCTAssertTrue(app.openTool("crop"))
            let done = app.buttons["mode.done"]
            XCTAssertTrue(done.waitForExistence(timeout: 5), "Crop shows Done")
            XCTAssertTrue(done.isHittable)
            XCTAssertFalse(app.buttons["export.copy"].exists, "Done takes Copy's place while Crop is open")
            attachScreenshot("OneThumb-crop-mode\(suffix)", app)
            app.buttons["crop.rotate"].tap()
            app.buttons["mode.cancel"].tap()
            XCTAssertTrue(app.buttons["tool.crop"].waitUntilNotSelected(timeout: 5), "Cancel closes Crop")
            XCTAssertEqual(app.staticTexts["editor.size"].label, size, "Cancel puts the turn back")
            XCTAssertTrue(app.openTool("crop"))
            XCTAssertTrue(done.waitForExistence(timeout: 5))
            done.tap()
            XCTAssertTrue(app.buttons["tool.crop"].waitUntilNotSelected(timeout: 5), "Done closes Crop")
            XCTAssertTrue(app.buttons["tool.redact"].isHittable, "Done goes back to the dock")
            XCTAssertTrue(app.buttons["export.copy"].waitForExistence(timeout: 5), "Copy is back after Done")

            XCTAssertTrue(app.openTool("text"), "Opening Text starts the typing")
            XCTAssertTrue(app.anyElement("note.field").exists)
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
            XCTAssertTrue(app.buttons["note.doneTyping"].exists, "The tray offers Done typing")
            XCTAssertTrue(app.buttons["export.copy"].isHittable, "Copy stays in reach over the keyboard")
            attachScreenshot("OneThumb-text-typing\(suffix)", app)
            app.terminate()
        }
    }

    func testAPinchZoomsOutBelowFit() {
        let app = launch("light")
        let canvas = app.anyElement("editor.canvas")
        XCTAssertTrue(canvas.waitForExistence(timeout: 15))
        canvas.pinch(withScale: 0.5, velocity: -1)
        let out = expectation(for: NSPredicate(format: "value BEGINSWITH %@", "Zoomed out"), evaluatedWith: canvas)
        wait(for: [out], timeout: 5)
        XCTAssertTrue(app.buttons["editor.zoom"].exists, "The chip shows the zoom after a pinch")
        attachScreenshot("OneThumb-zoomed-out", app)
        // A double tap that lands while the pinch's snap-back still runs on a busy runner can be lost (CI run
        // 49022839435: both tries timed out, with the picture still zoomed out). Tap again while it is, so the test
        // still proves that a double tap returns to fit, and never taps at fit, which would zoom in.
        let fit = NSPredicate(format: "NOT (value BEGINSWITH %@)", "Zoomed")
        for _ in 0..<3 {
            canvas.doubleTap()
            let fitted = XCTNSPredicateExpectation(predicate: fit, object: canvas)
            if XCTWaiter.wait(for: [fitted], timeout: 5) == .completed { return }
        }
        XCTFail("Double taps did not return the picture to fit. Value: \(String(describing: canvas.value))")
    }

    // MARK: Helpers

    private func waitForWords(_ app: XCUIApplication) {
        let chip = app.buttons["ready.hidden"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "The tray at rest has its hidden chip")
        let found = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value BEGINSWITH %@", "Tap a word"), object: chip)
        XCTAssertEqual(
            XCTWaiter.wait(for: [found], timeout: 60), .completed,
            "The look found no words to tap. The chip says: \(String(describing: chip.value))")
    }

    private func tapTitleWord(_ app: XCUIApplication) {
        app.anyElement("editor.canvas").coordinate(withNormalizedOffset: Self.titleWord).tap()
        if !app.buttons["redact.delete"].waitForExistence(timeout: 5) {
            attachScreenshot("OneThumb-word-tap-failed", app)
            let dock = app.buttons["tool.redact"].exists ? "still up" : "folded"
            XCTFail("A tap on the title hid nothing. The dock is \(dock)")
        }
    }

    private func boxCount(_ app: XCUIApplication) -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "editor.box.")).count
    }

    private func boxCountReaching(_ expected: Int, in app: XCUIApplication) -> Int {
        let deadline = Date().addingTimeInterval(5)
        while boxCount(app) != expected, Date() < deadline { usleep(100_000) }
        return boxCount(app)
    }

    /// The frame once it stops changing: the dock slides in and out with an animation.
    private func settledFrame(of element: XCUIElement) -> CGRect {
        var last = element.frame
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.25)
            let now = element.frame
            if now == last { return now }
            last = now
        }
        return last
    }

    private func assertSame(_ frame: CGRect, _ expected: CGRect, _ message: String, _ appearance: String) {
        let note = "\(message) in \(appearance): \(frame) against \(expected)"
        XCTAssertEqual(frame.minX, expected.minX, accuracy: 0.5, note)
        XCTAssertEqual(frame.minY, expected.minY, accuracy: 0.5, note)
        XCTAssertEqual(frame.width, expected.width, accuracy: 0.5, note)
        XCTAssertEqual(frame.height, expected.height, accuracy: 0.5, note)
    }

    /// The picture ends above the dock: the dock takes its room from the canvas instead of covering it.
    private func assertMadeRoom(_ app: XCUIApplication, _ folded: CGRect, _ what: String, _ appearance: String) {
        let picture = settledFrame(of: app.anyElement("editor.canvas"))
        let tray = app.tray.frame
        let note = "\(what) in \(appearance): picture \(picture), tray \(tray), folded \(folded)"
        XCTAssertTrue(tray.height > 0, "The dock has no tray. \(note)")
        XCTAssertLessThanOrEqual(picture.maxY, tray.minY + 1, "The picture runs under the dock. \(note)")
        XCTAssertLessThanOrEqual(picture.width, folded.width + 0.5, "The picture grew. \(note)")
    }

    private func drag(_ app: XCUIApplication, in image: CGRect, from start: CGVector, to end: CGVector) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        func point(_ fraction: CGVector) -> XCUICoordinate {
            origin.withOffset(
                CGVector(dx: image.minX + fraction.dx * image.width, dy: image.minY + fraction.dy * image.height))
        }
        point(start).press(forDuration: 0.2, thenDragTo: point(end))
    }

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
