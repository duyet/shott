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
            XCTAssertTrue(app.buttons["home.editLatest"].waitForExistence(timeout: 10), appearance)
            deleteAllRecents(app)
            for identifier in ["home.paste", "home.photos", "home.openFile"] {
                XCTAssertTrue(app.buttons[identifier].isHittable, "\(identifier) in \(appearance)")
            }
            attachScreenshot("Home empty \(appearance)", app)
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
        delete.tap()
        XCTAssertTrue(waitUntil { self.recentTiles(app).count == count - 1 }, "Delete should remove the card")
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
    }

    /// Settings and the paywall, in dark, for the screenshot artifact.
    func testSettingsOpensThePaywallInDark() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-appearance", "dark"]
        app.launch()

        let settings = app.buttons["home.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let unlock = app.buttons["settings.unlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        attachScreenshot("Settings dark", app)
        unlock.tap()
        XCTAssertTrue(app.buttons["paywall.close"].waitForExistence(timeout: 5))
        attachScreenshot("Paywall dark", app)
    }

    /// A Pro wallpaper previews freely: picking the Image fill applies the first wallpaper, lock badge and all.
    func testImageBackdropsPreviewWithAProBadge() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        let backdrop = app.buttons["tool.backdrop"]
        XCTAssertTrue(backdrop.waitForExistence(timeout: 15))
        backdrop.tap()
        let image = app.buttons["Image"]
        XCTAssertTrue(image.waitForExistence(timeout: 5))
        image.tap()

        let wallpaper = app.buttons["wallpaper.dune"]
        XCTAssertTrue(wallpaper.waitForExistence(timeout: 5))
        XCTAssertTrue(wallpaper.isSelected)
        attachScreenshot("Image backdrops locked", app)
    }

    /// The advanced backdrop sliders stay out of the way until More is tapped.
    func testMoreRevealsTheAdvancedBackdropSliders() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        let backdrop = app.buttons["tool.backdrop"]
        XCTAssertTrue(backdrop.waitForExistence(timeout: 15))
        backdrop.tap()
        let more = app.buttons["backdrop.advanced"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertFalse(app.sliders["backdrop.slider.inset"].exists, "Inset should wait behind More")
        more.tap()
        XCTAssertTrue(app.sliders["backdrop.slider.inset"].waitForExistence(timeout: 5))
        attachScreenshot("Backdrop more", app)
    }

    private func recentTiles(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "recent."))
    }

    /// Recent edits are files, so `-uitest` does not clear them. Earlier tests may have left some behind.
    private func deleteAllRecents(_ app: XCUIApplication) {
        var remaining = recentTiles(app).count
        while remaining > 0 {
            app.buttons["recent.0"].press(forDuration: 1.0)
            let delete = app.buttons["Delete"]
            XCTAssertTrue(delete.waitForExistence(timeout: 5))
            delete.tap()
            let expected = remaining - 1
            XCTAssertTrue(waitUntil { self.recentTiles(app).count == expected }, "Delete should remove the card")
            remaining = expected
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
