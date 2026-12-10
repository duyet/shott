import XCTest

/// The one-thumb editor with the dock folded, as it is for everyone (`-dockAtRest`): the picture and the action row, a
/// tap on the page around the picture to bring the dock up, a tap on a word to hide it, and each tool's tray. The dock
/// lies over the picture and never moves it. Captured in light and in dark as "OneThumb-rest", "OneThumb-ready",
/// "OneThumb-word-tapped", "OneThumb-hold-menu", "OneThumb-hide", "OneThumb-arrow", "OneThumb-text-typing" and
/// "OneThumb-backdrop" (the dark ones end in " dark"). The iPad and landscape captures are in IPadTests and LandscapeTests.
@MainActor
final class OneThumbTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "The iPad pass runs IPadTests")
    }

    /// The title of the fixture, "Messages": 100 point bold letters at x 60-about 500 and y 210-350 of its 1179 by 2556
    /// pixels (App/Home/SampleScreenshot.swift), alone in the upper part of the picture and well above the dock.
    private static let titleWord = CGVector(dx: 0.22, dy: 0.11)

    /// `-fixturePrivate` adds an email line, which opens already hidden: one box is there before any tap.
    private func launch(_ appearance: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-fixturePrivate", "-uitest", "-dockAtRest", "-appearance", appearance]
        app.launch()
        return app
    }

    /// The dock is folded on open: the picture and the action row, and none of the six tools. A tap on the page
    /// around the picture shows it, and another folds it. The canvas keeps its frame folded, shown and with a tool
    /// open, since the dock lies over it. (Hide is the tool here: Backdrop and Crop change the picture itself.)
    func testTheDockStartsFoldedAndNeverMovesTheCanvas() {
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

            // The ways out are one group at the top right, and Tools under the picture shows the dock.
            XCTAssertTrue(app.anyElement("export.share").waitUntilHittable(), "Share is beside Copy")
            XCTAssertTrue(app.buttons["export.save"].waitUntilHittable(), "Save is beside Copy")
            attachScreenshot("OneThumb-export-group\(suffix)", app)
            let expand = app.buttons["dock.expand"]
            XCTAssertTrue(expand.isHittable, "Folded, the action row offers the tools")
            attachScreenshot("OneThumb-folded\(suffix)", app)
            expand.tap()
            XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 5), "Tools shows the dock")
            assertSame(settledFrame(of: canvas), folded, "Tools moved the canvas", appearance)
            let fold = app.buttons["dock.fold"]
            XCTAssertTrue(fold.waitForExistence(timeout: 5), "With the dock up the same button folds it")
            fold.tap()
            XCTAssertTrue(app.buttons["tool.redact"].waitForNonExistence(timeout: 5), "Tools folds the dock")

            app.tapMargin()
            XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 5), "A tap on the page shows the dock")
            XCTAssertTrue(app.buttons["tool.redact"].isHittable)
            XCTAssertTrue(app.tray.exists, "The dock has its tray")
            assertSame(settledFrame(of: canvas), folded, "The dock moved the canvas", appearance)
            attachScreenshot("OneThumb-ready\(suffix)", app)

            app.tapMargin()
            XCTAssertTrue(app.buttons["tool.redact"].waitForNonExistence(timeout: 5), "Another tap folds the dock")
            assertSame(settledFrame(of: canvas), folded, "Folding the dock moved the canvas", appearance)

            app.tapMargin()
            XCTAssertTrue(app.openTool("redact"), "A tap on a tool opens it")
            assertSame(settledFrame(of: canvas), folded, "Opening Hide moved the canvas", appearance)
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

    /// A hold on the picture opens the small menu at the finger. Arrow in it adds an arrow that points at the held
    /// spot, as one undo step, and a tap outside the menu puts it away and changes nothing.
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

    /// The captures of each tool's tray: Hide with a box picked, Arrow with one arrow, Backdrop, and Text with the
    /// keyboard up, where Copy is still in reach.
    func testEachToolsTrayOnTheDock() {
        for appearance in ["light", "dark"] {
            let app = launch(appearance)
            let suffix = appearance == "dark" ? " dark" : ""
            XCTAssertTrue(app.anyElement("editor.canvas").waitForExistence(timeout: 15), appearance)
            app.tapMargin()
            XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 5), "A tap on the page shows the dock")
            waitForWords(app)

            // Hide, with a word hidden by a tap and picked.
            XCTAssertTrue(app.openTool("redact"))
            tapTitleWord(app)
            XCTAssertTrue(app.buttons["redact.delete"].waitForExistence(timeout: 5), "The tapped word is a picked box")
            attachScreenshot("OneThumb-hide\(suffix)", app)
            XCTAssertTrue(app.closeTool("redact"))

            // Arrow, with one arrow drawn in the upper half.
            XCTAssertTrue(app.openTool("arrow"))
            let surface = app.anyElement("editor.arrowSurface")
            XCTAssertTrue(surface.waitForExistence(timeout: 5), "The Arrow tool offers the picture to draw on")
            drag(app, in: surface.frame, from: CGVector(dx: 0.2, dy: 0.42), to: CGVector(dx: 0.62, dy: 0.28))
            XCTAssertTrue(app.anyElement("editor.arrow.0").waitForExistence(timeout: 10), "A drag draws an arrow")
            attachScreenshot("OneThumb-arrow\(suffix)", app)
            XCTAssertTrue(app.closeTool("arrow"))

            // Backdrop.
            XCTAssertTrue(app.openTool("backdrop"))
            XCTAssertTrue(app.buttons["gradient.0"].waitForExistence(timeout: 5), "The tray shows the swatches")
            XCTAssertTrue(app.anyElement("backdrop.choices").exists, "Every backdrop is in one row")
            XCTAssertTrue(app.buttons["gradient.0"].isHittable, "A backdrop is one tap, with no More")
            XCTAssertTrue(app.sliders["backdrop.slider.padding"].isHittable, "Size is in view, with no More")
            attachScreenshot("OneThumb-backdrop\(suffix)", app)
            XCTAssertTrue(app.closeTool("backdrop"))

            // A tap on the backdrop, the strip above the screenshot, opens Backdrop.
            app.anyElement("editor.canvas").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.012)).tap()
            XCTAssertTrue(
                app.buttons["tool.backdrop"].waitUntilSelected(timeout: 5), "A tap on the backdrop opens Backdrop")
            XCTAssertTrue(app.closeTool("backdrop"))

            // Crop is a mode: Cancel and Done take the top bar. Cancel puts the turn back, Done goes back to the dock.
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

            // Text starts typing in a note at once, with the keyboard up and Copy still on screen.
            XCTAssertTrue(app.openTool("text"), "Opening Text starts the typing")
            XCTAssertTrue(app.anyElement("note.field").exists)
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
            XCTAssertTrue(app.buttons["note.doneTyping"].exists, "The tray offers Done typing")
            XCTAssertTrue(app.buttons["export.copy"].isHittable, "Copy stays in reach over the keyboard")
            attachScreenshot("OneThumb-text-typing\(suffix)", app)
            app.terminate()
        }
    }

    /// A pinch zooms out below the fitted size, the chip says how far, and a double tap fits the picture again.
    func testAPinchZoomsOutBelowFit() {
        let app = launch("light")
        let canvas = app.anyElement("editor.canvas")
        XCTAssertTrue(canvas.waitForExistence(timeout: 15))
        canvas.pinch(withScale: 0.5, velocity: -1)
        let out = expectation(for: NSPredicate(format: "value BEGINSWITH %@", "Zoomed out"), evaluatedWith: canvas)
        wait(for: [out], timeout: 5)
        XCTAssertTrue(app.buttons["editor.zoom"].exists, "The chip shows the zoom after a pinch")
        attachScreenshot("OneThumb-zoomed-out", app)
        canvas.doubleTap()
        let fit = expectation(
            for: NSPredicate(format: "NOT (value BEGINSWITH %@)", "Zoomed"), evaluatedWith: canvas)
        wait(for: [fit], timeout: 15)
    }

    // MARK: Helpers

    /// Waits for the look at the words, which runs after the editor opens: the tray at rest says "Tap a word to hide
    /// it" once it has found some. Needs the dock up with nothing open or picked.
    private func waitForWords(_ app: XCUIApplication) {
        let hint = app.anyElement("ready.hint")
        XCTAssertTrue(hint.waitForExistence(timeout: 5), "The tray at rest has its line")
        let found = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label BEGINSWITH %@", "Tap a word"), object: hint)
        XCTAssertEqual(
            XCTWaiter.wait(for: [found], timeout: 60), .completed,
            "The look found no words to tap. The tray says: \(hint.label)")
    }

    /// One tap on the fixture's title. Fails when the tap did not hide the word (it may have folded the dock).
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

    /// The box count once it reaches `expected`, or what it is after 5 seconds.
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

    /// Drags across the picture. Both points are fractions of it, from its top-left corner.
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
