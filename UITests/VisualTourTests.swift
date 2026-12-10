import XCTest

/// Screens the editor flow tests do not reach. Each capture lands in the ui-screenshots CI artifact.
@MainActor
final class VisualTourTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// First run, in both appearances: the empty Home with every way to open an image within reach.
    func testEmptyHomeOffersEveryOpenActionInLightAndDark() {
        let app = XCUIApplication()
        for appearance in ["light", "dark"] {
            app.launchArguments = ["-uitest", "-appearance", appearance]
            app.launch()
            XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 10), appearance)
            deleteAllRecents(app)
            for identifier in ["home.photos", "home.openFile"] {
                XCTAssertTrue(app.buttons[identifier].isHittable, "\(identifier) in \(appearance)")
            }
            attachScreenshot("Home empty \(appearance)", app)
        }
    }

    /// The first screen a new user sees: Home with the usage question, in light, dark and the first accessibility size.
    /// `-show-consent` shows the card without turning analytics on, so nothing is sent.
    func testConsentCardOnHomeInLightDarkAndLargeText() {
        let app = XCUIApplication()
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        let variants: [(String, [String])] = [
            ("light", ["-appearance", "light"]), ("dark", ["-appearance", "dark"]), ("large text", large),
        ]
        for (name, extra) in variants {
            app.launchArguments = ["-uitest", "-show-consent"] + extra
            app.launch()
            XCTAssertTrue(app.buttons["consent.allow"].waitForExistence(timeout: 10), "Consent card in \(name)")
            XCTAssertTrue(app.buttons["consent.decline"].exists, "No thanks in \(name)")
            attachScreenshot("Home consent \(name)", app)
            app.terminate()
        }
    }

    /// A copied edit lands in Recent, reopens with its backdrop, and a long press deletes it.
    func testCopiedEditReopensFromRecentAndDeletes() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.backdrop"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("backdrop"))
        XCTAssertTrue(app.closeTool("backdrop"))
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()

        let newest = app.buttons["recent.0"]
        XCTAssertTrue(newest.waitForExistence(timeout: 15), "Copy should keep the edit in Recent")
        attachScreenshot("Home recent", app)
        let count = recentTiles(app).count

        newest.tap()
        let size = app.staticTexts["editor.size"]
        XCTAssertTrue(size.waitForExistence(timeout: 10), "A tap on a Recent card should reopen the editor")
        let width = try XCTUnwrap(size.label.split(separator: " ").compactMap { Int($0) }.first, size.label)
        XCTAssertGreaterThan(width, 1179, "The reopened edit should still have its backdrop")
        attachScreenshot("Recent reopened", app)
        app.buttons["editor.done"].tap()

        XCTAssertTrue(newest.waitForExistence(timeout: 10))
        XCTAssertEqual(recentTiles(app).count, count, "Reopening without a change should not add a card")
        newest.press(forDuration: 1.0)
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        attachScreenshot("Recent menu", app)
        // The grid is lazy: with more edits below the screen the tile count stays put after a delete, so the first
        // tile's label ("Recent edit 1 of 12") tells the delete happened.
        // While a delete animates, the leaving tile and the one taking its place can both answer to "recent.0".
        let first = newest.firstMatch
        let before = first.label
        delete.tap()
        XCTAssertTrue(waitUntil { !first.exists || first.label != before }, "Delete should remove the card")
    }

    /// Two copied edits, one reopened: Recent in More lists both, and a tap on the other one switches to it.
    func testStackSwitchesBetweenRecentEdits() throws {
        let app = XCUIApplication()
        for _ in 0..<2 {
            app.launchArguments = ["-fixture", "-uitest"]
            app.launch()
            XCTAssertTrue(app.buttons["tool.backdrop"].waitForExistence(timeout: 15))
            XCTAssertTrue(app.openTool("backdrop"))
            XCTAssertTrue(app.closeTool("backdrop"))
            let copy = app.buttons["export.copy"]
            XCTAssertTrue(copy.waitForExistence(timeout: 5))
            copy.tap()
            XCTAssertTrue(app.buttons["recent.1"].waitForExistence(timeout: 15) || app.buttons["recent.0"].exists)
            app.terminate()
        }
        app.launchArguments = ["-uitest", "-appearance", "dark"]
        app.launch()
        let newest = app.buttons["recent.0"]
        XCTAssertTrue(newest.waitForExistence(timeout: 15))
        XCTAssertGreaterThanOrEqual(recentTiles(app).count, 2)
        newest.tap()

        // Recent is in the tray More opens, and shows once the other edits are listed.
        XCTAssertTrue(app.buttons["editor.more"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.openMore(), "More opens its tray")
        let stack = app.buttons["editor.stack"]
        XCTAssertTrue(stack.waitForExistence(timeout: 10), "With another recent edit, More offers Recent")
        stack.tap()
        let other = app.buttons["stack.1"]
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        attachScreenshot("Recent stack dark", app)
        other.tap()

        XCTAssertTrue(app.staticTexts["editor.size"].waitForExistence(timeout: 10), "The other edit opens in place")
        XCTAssertTrue(app.openMore(), "More opens again on the other edit")
        XCTAssertTrue(stack.waitForExistence(timeout: 5), "The other edit still offers Recent")
        app.buttons["editor.more"].tap()
        XCTAssertFalse(app.buttons["recent.0"].exists, "Switching stays in the editor and does not go back to Home")
        app.buttons["editor.done"].tap()
        XCTAssertTrue(app.buttons["recent.0"].waitForExistence(timeout: 10), "Done still goes back to Home")
    }

    /// The pastel editor in dark, for the screenshot artifact.
    func testEditorFollowsDarkAppearance() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest", "-appearance", "dark"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.backdrop"].waitForExistence(timeout: 15))
        attachScreenshot("Editor dark", app)
        XCTAssertTrue(app.openTool("backdrop"))
        attachScreenshot("Backdrop dark", app)
        XCTAssertTrue(app.closeTool("backdrop"))

        // A box and its tray, then the Hide tool, then Copy, all in dark.
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.3))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.36))
        from.press(forDuration: 0.2, thenDragTo: to)
        if app.buttons["redact.scope"].waitForExistence(timeout: 10) { attachScreenshot("Box bar dark", app) }
        // A tap on the tool of the picked box lets go of it. A second one opens Hide.
        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.closeTool("redact"))
        XCTAssertTrue(app.openTool("redact"))
        attachScreenshot("Hide panel dark", app)
        XCTAssertTrue(app.closeTool("redact"))
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        attachScreenshot("Copied dark", app)
    }

    /// Settings in dark, for the screenshot artifact.
    func testSettingsInDark() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-appearance", "dark"]
        app.launch()

        let settings = app.buttons["home.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        XCTAssertTrue(app.staticTexts["settings.title"].waitForExistence(timeout: 5))
        attachScreenshot("Settings dark", app)
    }

    /// Settings clears every Recent edit, and Home shows none when Settings closes.
    func testSettingsClearsRecentEdits() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(app.buttons["tool.backdrop"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("backdrop"))
        XCTAssertTrue(app.closeTool("backdrop"))
        app.buttons["editor.done"].tap()
        XCTAssertTrue(app.buttons["recent.0"].waitForExistence(timeout: 15), "Back keeps the edit in Recent")

        app.buttons["home.settings"].tap()
        XCTAssertTrue(app.staticTexts["settings.title"].waitForExistence(timeout: 5))
        let clear = app.buttons["settings.clearRecents"]
        var swipes = 0
        while !(clear.exists && clear.isHittable) && swipes < 4 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(clear.isHittable, "Settings offers Clear recent edits")
        attachScreenshot("Settings clear recents", app)
        clear.tap()
        let confirm = app.alerts.buttons["Clear"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Clearing asks first")
        confirm.tap()
        XCTAssertTrue(waitUntil { clear.label == "Recent edits cleared" }, "The row says when it is done")
        app.buttons["panel.done"].tap()
        XCTAssertTrue(waitUntil { self.recentTiles(app).count == 0 }, "Home shows no recent edit after the clear")
    }

    /// The wallpapers are in the Backdrop tray's one row: a tap on the meadow applies it.
    func testImageFillAppliesAWallpaper() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.backdrop"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("backdrop"))
        app.tapSwatch("wallpaper.meadow")
        let wallpaper = app.buttons["wallpaper.meadow"]
        XCTAssertTrue(wallpaper.waitUntilSelected(timeout: 5))
        attachScreenshot("Image backdrops", app)
    }

    /// Size and Inset are under the backdrops at once. The rest of the sliders wait behind the tray's More.
    func testMoreRevealsTheAdvancedBackdropSliders() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.backdrop"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("backdrop"))
        let more = app.buttons["backdrop.advanced"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertTrue(app.sliders["backdrop.slider.padding"].isHittable, "Size needs no More")
        XCTAssertTrue(app.sliders["backdrop.slider.inset"].isHittable, "Inset needs no More")
        XCTAssertFalse(app.sliders["backdrop.slider.outerRadius"].exists, "The other sliders wait behind More")
        more.tap()
        XCTAssertTrue(app.sliders["backdrop.slider.shadow"].waitForExistence(timeout: 5), "Shadow is behind More")
        XCTAssertTrue(app.sliders["backdrop.slider.outerRadius"].waitForExistence(timeout: 5))
        attachScreenshot("Backdrop more", app)
    }

    private func recentTiles(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "recent."))
    }

    /// Recent edits are files, so `-uitest` does not clear them. Earlier tests may have left some behind. The grid is
    /// lazy, so while more edits wait below the screen the tile count stays put after a delete. The first tile's label
    /// says how many are left ("Recent edit 1 of 12"), so a delete always changes it or removes the tile.
    private func deleteAllRecents(_ app: XCUIApplication) {
        // While a delete animates, the leaving tile and the one taking its place can both answer to "recent.0".
        let first = app.buttons["recent.0"].firstMatch
        while first.exists {
            let before = first.label
            first.press(forDuration: 1.0)
            let delete = app.buttons["Delete"]
            XCTAssertTrue(delete.waitForExistence(timeout: 5))
            delete.tap()
            guard waitUntil({ !first.exists || first.label != before }) else {
                XCTFail("Delete should remove the card")
                return
            }
        }
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return condition()
    }

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
