import XCTest

/// Several screenshots in one edit: three open together on one backdrop, the strip picks the active one, the layout
/// controls turn the row into a grid, a drag in Backdrop moves one screenshot by itself, and Copy keeps the edit.
/// Captured in light and dark as "Multi-backdrop", "Multi-row", "Multi-strip", "Multi-grid" and "Multi-moved".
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
            XCTAssertFalse(app.buttons["editor.addImages"].exists, "Add screenshot is in More, for one screenshot")
            waitForTheScanOnOpen(app)
            XCTAssertTrue(first.isSelected, "The first screenshot starts active")

            // One backdrop for all three. The Backdrop tray also holds the layout controls, behind its More.
            XCTAssertTrue(app.openTool("backdrop"))
            let gradient = app.buttons["gradient.2"]
            XCTAssertTrue(gradient.waitForExistence(timeout: 5))
            gradient.tap()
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

            // Reset positions, with the arrangements, puts it back.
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

    /// One screenshot has no strip, and Add screenshot in More adds more.
    func testOneScreenshotOffersAdd() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(app.buttons["editor.more"].waitForExistence(timeout: 15))
        XCTAssertFalse(element(app, "editor.strip").exists, "One screenshot has no strip")
        XCTAssertTrue(app.openMore(), "More opens its tray")
        XCTAssertTrue(app.buttons["editor.addImages"].waitForExistence(timeout: 5), "One screenshot offers +")
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// Each new screenshot is read for private details on open. Find private in the Hide tray is idle again when all
    /// are done. Then the tray at rest, with the strip.
    private func waitForTheScanOnOpen(_ app: XCUIApplication) {
        XCTAssertTrue(app.openTool("redact"))
        let find = app.buttons["redact.auto"]
        XCTAssertTrue(find.waitForExistence(timeout: 5))
        let idle = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: find)
        wait(for: [idle], timeout: 60)
        XCTAssertTrue(app.closeTool("redact"))
        // The strip comes back in the tray at rest, in one piece.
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
