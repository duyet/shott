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

        let backdrop = app.buttons["tool.backdrop"]
        XCTAssertTrue(backdrop.waitForExistence(timeout: 15))
        backdrop.tap()
        let done = app.buttons["panel.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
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

    /// Two copied edits, one reopened: the stack button lists both, and a tap on the other one switches to it.
    func testStackSwitchesBetweenRecentEdits() throws {
        let app = XCUIApplication()
        for _ in 0..<2 {
            app.launchArguments = ["-fixture", "-uitest"]
            app.launch()
            let backdrop = app.buttons["tool.backdrop"]
            XCTAssertTrue(backdrop.waitForExistence(timeout: 15))
            backdrop.tap()
            let done = app.buttons["panel.done"]
            XCTAssertTrue(done.waitForExistence(timeout: 5))
            done.tap()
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

        let stack = app.buttons["editor.stack"]
        XCTAssertTrue(stack.waitForExistence(timeout: 10), "With another recent edit, the editor offers the stack")
        stack.tap()
        let other = app.buttons["stack.1"]
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        attachScreenshot("Recent stack dark", app)
        other.tap()

        XCTAssertTrue(app.staticTexts["editor.size"].waitForExistence(timeout: 10), "The other edit opens in place")
        XCTAssertTrue(stack.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["recent.0"].exists, "Switching stays in the editor and does not go back to Home")
        app.buttons["editor.done"].tap()
        XCTAssertTrue(app.buttons["recent.0"].waitForExistence(timeout: 10), "Done still goes back to Home")
    }

    /// The pastel editor in dark, for the screenshot artifact.
    func testEditorFollowsDarkAppearance() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest", "-appearance", "dark"]
        app.launch()

        let backdrop = app.buttons["tool.backdrop"]
        XCTAssertTrue(backdrop.waitForExistence(timeout: 15))
        attachScreenshot("Editor dark", app)
        backdrop.tap()
        XCTAssertTrue(app.buttons["panel.done"].waitForExistence(timeout: 5))
        attachScreenshot("Backdrop dark", app)
        app.buttons["panel.done"].tap()

        // A box and its bar, then the Hide panel, then Copy, all in dark.
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.3))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.36))
        from.press(forDuration: 0.2, thenDragTo: to)
        if app.buttons["redact.scope"].waitForExistence(timeout: 10) { attachScreenshot("Box bar dark", app) }
        let redact = app.buttons["tool.redact"]
        XCTAssertTrue(redact.waitForExistence(timeout: 5))
        redact.tap()
        XCTAssertTrue(app.buttons["panel.done"].waitForExistence(timeout: 5))
        attachScreenshot("Hide panel dark", app)
        app.buttons["panel.done"].tap()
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
        let backdrop = app.buttons["tool.backdrop"]
        XCTAssertTrue(backdrop.waitForExistence(timeout: 15))
        backdrop.tap()
        let done = app.buttons["panel.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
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

    /// Picking the Image fill applies the first wallpaper, the meadow.
    func testImageFillAppliesAWallpaper() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        let backdrop = app.buttons["tool.backdrop"]
        XCTAssertTrue(backdrop.waitForExistence(timeout: 15))
        backdrop.tap()
        let image = app.buttons["Image"]
        XCTAssertTrue(image.waitForExistence(timeout: 5))
        image.tap()

        let wallpaper = app.buttons["wallpaper.meadow"]
        XCTAssertTrue(wallpaper.waitForExistence(timeout: 5))
        XCTAssertTrue(wallpaper.isSelected)
        attachScreenshot("Image backdrops", app)
    }

    /// Inset is a main slider. Outer corners stay out of the way until More is tapped.
    func testMoreRevealsTheAdvancedBackdropSliders() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        let backdrop = app.buttons["tool.backdrop"]
        XCTAssertTrue(backdrop.waitForExistence(timeout: 15))
        backdrop.tap()
        let more = app.buttons["backdrop.advanced"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertTrue(app.sliders["backdrop.slider.inset"].exists, "Inset is a main slider")
        XCTAssertFalse(app.sliders["backdrop.slider.outerRadius"].exists, "Outer corners should wait behind More")
        more.tap()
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
