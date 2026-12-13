import XCTest

@MainActor
final class MultiImageFlowTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "The iPad pass runs IPadTests")
    }

    func testSeveralScreenshotsOnOneBackdrop() {
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-fixtureSeveral", "-uitest", "-appearance", appearance]
            app.launch()
            let suffix = appearance == "dark" ? " dark" : ""

            let first = element(app, "strip.image.0")
            XCTAssertTrue(first.waitForExistence(timeout: 15), "Three screenshots show a strip")
            XCTAssertTrue(element(app, "strip.image.2").exists)
            XCTAssertFalse(element(app, "strip.image.3").exists, "One thumbnail for each screenshot")
            XCTAssertTrue(element(app, "strip.add").exists, "The strip ends with +")
            XCTAssertTrue(app.buttons["tool.add"].exists, "Add stays on the dock while the edit has room")
            waitForTheScanOnOpen(app)
            XCTAssertTrue(first.isSelected, "The first screenshot starts active")

            XCTAssertTrue(app.openTool("backdrop"))
            app.tapSwatch("gradient.2")
            app.expandOptions("backdrop.advanced")
            XCTAssertTrue(
                app.buttons["layout.style.grid"].waitForExistence(timeout: 5),
                "The Backdrop tray lays out several screenshots")
            app.collapseOptions("backdrop.advanced")
            attachScreenshot("Multi-backdrop\(suffix)", app)
            XCTAssertTrue(app.closeTool("backdrop"))
            XCTAssertTrue(first.waitForExistence(timeout: 5), "The strip comes back when the tool is put away")
            attachScreenshot("Multi-row\(suffix)", app)

            let second = element(app, "strip.image.1")
            second.tap()
            XCTAssertTrue(second.isSelected, "A tap on a thumbnail makes it active")
            XCTAssertFalse(first.isSelected)

            app.buttons["strip.layout"].tap()
            let grid = app.buttons["layout.style.grid"]
            XCTAssertTrue(grid.waitForExistence(timeout: 5), "The layout button opens the arrangements")
            XCTAssertTrue(app.buttons["layout.style.row"].isSelected, "Several screenshots start in a row")
            XCTAssertTrue(app.sliders["layout.gap"].exists)
            attachScreenshot("Multi-strip\(suffix)", app)

            grid.tap()
            XCTAssertTrue(grid.isSelected)
            XCTAssertTrue(app.buttons["editor.undo"].isEnabled, "A new arrangement is a step Undo can take back")
            app.buttons["strip.layout"].tap()
            XCTAssertTrue(grid.waitForNonExistence(timeout: 5))
            attachScreenshot("Multi-grid\(suffix)", app)

            // With Backdrop open a drag on one screenshot moves that one alone, as one undo step. The second one
            // sits in the top row, clear of the dock, and goes down and to the left over its neighbors.
            XCTAssertTrue(app.openTool("backdrop"))
            let moved = element(app, "backdrop.move.1")
            XCTAssertTrue(moved.waitForExistence(timeout: 5), "Backdrop offers each screenshot to move")
            XCTAssertEqual(moved.value as? String, "In its place")
            let from = moved.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let by = CGVector(dx: -moved.frame.width * 0.4, dy: moved.frame.height * 0.3)
            from.press(forDuration: 0.2, thenDragTo: from.withOffset(by))
            let isMoved = expectation(for: NSPredicate(format: "value == %@", "Moved"), evaluatedWith: moved)
            wait(for: [isMoved], timeout: 5)
            XCTAssertTrue(app.closeTool("backdrop"))
            attachScreenshot("Multi-moved\(suffix)", app)

            app.buttons["strip.layout"].tap()
            let reset = app.buttons["layout.resetPositions"]
            XCTAssertTrue(reset.waitForExistence(timeout: 5), "The layout controls offer Reset positions")
            XCTAssertTrue(reset.isEnabled, "A moved screenshot can be put back")
            reset.tap()
            let isReset = expectation(for: NSPredicate(format: "isEnabled == false"), evaluatedWith: reset)
            wait(for: [isReset], timeout: 5)
            app.buttons["strip.layout"].tap()
            XCTAssertTrue(reset.waitForNonExistence(timeout: 5))

            let copy = app.buttons["export.copy"]
            XCTAssertTrue(copy.waitForExistence(timeout: 5))
            copy.tap()
            XCTAssertTrue(app.buttons["recent.0"].waitForExistence(timeout: 15), "Copy keeps the edit in Recent")
            app.terminate()
        }
    }

    /// Issue #52: the active screenshot of several shows handles. A drag on a corner resizes it and a drag on the knob
    /// turns it, each one undo step, and Reset in the hold menu puts it back at its place, size and angle.
    func testResizeAndTurnTheActiveScreenshot() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixtureSeveral", "-uitest"]
        app.launch()
        XCTAssertTrue(element(app, "strip.image.0").waitForExistence(timeout: 15), "Three screenshots show a strip")
        waitForTheScanOnOpen(app)

        // On a backdrop, in a grid, the second screenshot sits in the top row, clear of the dock, with room to turn.
        XCTAssertTrue(app.openTool("backdrop"))
        app.tapSwatch("gradient.2")
        XCTAssertTrue(app.closeTool("backdrop"))
        app.buttons["strip.layout"].tap()
        let grid = app.buttons["layout.style.grid"]
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        grid.tap()
        app.buttons["strip.layout"].tap()
        XCTAssertTrue(grid.waitForNonExistence(timeout: 5))
        let second = element(app, "strip.image.1")
        second.tap()
        XCTAssertTrue(second.isSelected)

        let size = element(app, "image.resize.topTrailing")
        XCTAssertTrue(size.waitForExistence(timeout: 5), "The active screenshot of several shows its handles")
        XCTAssertEqual(size.value as? String, "100 percent")
        let corner = size.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        corner.press(forDuration: 0.1, thenDragTo: corner.withOffset(CGVector(dx: -30, dy: 30)))
        let isResized = expectation(for: NSPredicate(format: "value != %@", "100 percent"), evaluatedWith: size)
        wait(for: [isResized], timeout: 5)
        attachScreenshot("Multi-image resized", app)

        let turn = element(app, "image.rotate")
        XCTAssertTrue(turn.waitForExistence(timeout: 5), "A knob turns the screenshot")
        XCTAssertEqual(turn.value as? String, "0 degrees")
        let knob = turn.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        knob.press(forDuration: 0.1, thenDragTo: knob.withOffset(CGVector(dx: 60, dy: 20)))
        let isTurned = expectation(for: NSPredicate(format: "value != %@", "0 degrees"), evaluatedWith: turn)
        wait(for: [isTurned], timeout: 5)
        attachScreenshot("Multi-image rotated", app)

        app.buttons["editor.undo"].tap()
        let isUpright = expectation(for: NSPredicate(format: "value == %@", "0 degrees"), evaluatedWith: turn)
        wait(for: [isUpright], timeout: 5)
        XCTAssertNotEqual(size.value as? String, "100 percent", "Undo takes back the turn alone")

        // A hold on the middle of the card, between its corner dots, opens the menu there.
        let topLeading = element(app, "image.resize.topLeading").frame
        let bottomTrailing = element(app, "image.resize.bottomTrailing").frame
        let center = CGVector(
            dx: (topLeading.midX + bottomTrailing.midX) / 2, dy: (topLeading.midY + bottomTrailing.midY) / 2)
        let middle = app.coordinate(withNormalizedOffset: .zero).withOffset(center)
        middle.press(forDuration: 1.2)
        let reset = app.buttons["hold.resetImage"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5), "The hold menu offers Reset on a resized screenshot")
        reset.tap()
        let isBack = expectation(for: NSPredicate(format: "value == %@", "100 percent"), evaluatedWith: size)
        wait(for: [isBack], timeout: 5)
    }

    /// With no backdrop a grid of three runs from the top of the canvas to under the dock. The top screenshot's knob
    /// turns into the card instead of under the top bar, and the bottom one's grip comes up clear of the dock; a drag
    /// on each still turns and moves its screenshot.
    func testHandlesStayClearOfTheTopBarAndTheDock() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixtureSeveral", "-uitest"]
        app.launch()
        XCTAssertTrue(element(app, "strip.image.0").waitForExistence(timeout: 15), "Three screenshots show a strip")
        waitForTheScanOnOpen(app)
        app.buttons["strip.layout"].tap()
        let grid = app.buttons["layout.style.grid"]
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        grid.tap()
        app.buttons["strip.layout"].tap()
        XCTAssertTrue(grid.waitForNonExistence(timeout: 5))

        let topBar = app.buttons["export.copy"].frame
        let tray = element(app, "editor.tray")
        XCTAssertTrue(tray.waitForExistence(timeout: 5), "The dock is up under -uitest")

        let turn = element(app, "image.rotate")
        XCTAssertTrue(turn.waitForExistence(timeout: 5), "The first screenshot shows its handles")
        XCTAssertGreaterThanOrEqual(turn.frame.minY, topBar.maxY, "The knob is clear of the top bar")
        XCTAssertLessThanOrEqual(turn.frame.maxY, tray.frame.minY, "The knob is clear of the dock")
        attachScreenshot("Multi-handles knob inside", app)
        let knob = turn.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        knob.press(forDuration: 0.1, thenDragTo: knob.withOffset(CGVector(dx: 60, dy: 20)))
        let isTurned = expectation(for: NSPredicate(format: "value != %@", "0 degrees"), evaluatedWith: turn)
        wait(for: [isTurned], timeout: 5)
        app.buttons["editor.undo"].tap()

        let third = element(app, "strip.image.2")
        third.tap()
        XCTAssertTrue(third.isSelected)
        let grip = element(app, "image.move")
        XCTAssertTrue(grip.waitForExistence(timeout: 5), "The third screenshot shows its grip")
        let dockTop = tray.frame.minY
        let isClear = expectation(for: NSPredicate { _, _ in grip.frame.maxY <= dockTop }, evaluatedWith: grip)
        wait(for: [isClear], timeout: 5)
        XCTAssertGreaterThanOrEqual(
            element(app, "image.resize.topLeading").frame.minY, topBar.maxY, "Moving up keeps its top dots in view")
        attachScreenshot("Multi-handles above the dock", app)
        XCTAssertEqual(grip.value as? String, "In its place")
        let from = grip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 40, dy: -40)))
        let isMoved = expectation(for: NSPredicate(format: "value == %@", "Moved"), evaluatedWith: grip)
        wait(for: [isMoved], timeout: 5)
    }

    /// Issue #48: adding another screenshot was two steps away, behind More. Add is the dock's seventh tool. On a
    /// phone half of it shows at the row's edge, and a tap on that half opens the photo picker with no swipe.
    /// The captures also show the Hide tray's Text or Area switch at a phone's width (issue #49).
    func testOneScreenshotOffersAddOnTheDock() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        let add = app.buttons["tool.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 15), "One screenshot offers Add on the dock")
        XCTAssertFalse(element(app, "editor.strip").exists, "One screenshot has no strip")
        XCTAssertLessThan(
            add.frame.minX, app.tray.frame.maxX - 16, "Add shows at the row's edge before any swipe: \(add.frame)")
        XCTAssertTrue(app.buttons["tool.crop"].isHittable, "The six tools stay in reach beside it")
        attachScreenshot("Dock with Add", app)

        XCTAssertTrue(app.openTool("redact"))
        let scope = app.buttons["redact.scope"]
        XCTAssertTrue(scope.waitForExistence(timeout: 5), "Hide shows its Text or Area switch")
        XCTAssertEqual(scope.label, "Hide", "The switch keeps its name where only its symbols fit")
        attachScreenshot("Hide tray switch", app)
        XCTAssertTrue(app.closeTool("redact"))

        add.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        // The picker is the system's: it has a Cancel, or it covers the dock.
        let pickerIsUp = app.buttons["Cancel"].waitForExistence(timeout: 10) || !app.buttons["tool.redact"].isHittable
        attachScreenshot("Add opens the picker", app)
        XCTAssertTrue(pickerIsUp, "A tap on Add opens the photo picker")
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func waitForTheScanOnOpen(_ app: XCUIApplication) {
        XCTAssertTrue(app.openTool("redact"))
        let find = app.buttons["redact.auto"]
        XCTAssertTrue(find.waitForExistence(timeout: 5))
        let idle = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: find)
        wait(for: [idle], timeout: 60)
        XCTAssertTrue(app.closeTool("redact"))
        XCTAssertTrue(element(app, "strip.image.0").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 5))
    }

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
