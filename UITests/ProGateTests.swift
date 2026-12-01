import XCTest

@MainActor
final class ProGateTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Experience first: a Pro backdrop previews freely, and the paywall appears only when the user tries to export it.
    func testMeshBackdropShowsThePaywallOnCopy() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["editor.canvas"].waitForExistence(timeout: 15))
        app.buttons["tool.backdrop"].tap()
        let mesh = app.buttons["Mesh"]
        XCTAssertTrue(mesh.waitForExistence(timeout: 5))
        var attempts = 0
        while !mesh.isHittable && attempts < 4 {
            app.scrollViews.firstMatch.swipeUp(velocity: .slow)
            attempts += 1
        }
        mesh.tap()
        attachScreenshot("1 Mesh previewed", app)

        app.buttons["panel.done"].tap()
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()

        XCTAssertTrue(
            app.buttons["paywall.close"].waitForExistence(timeout: 5), "Copying a mesh backdrop should show the paywall"
        )
        XCTAssertTrue(app.staticTexts["One-time purchase. No subscription."].exists)
        attachScreenshot("2 Paywall", app)
    }

    func testSettingsOpensFromHome() {
        let app = XCUIApplication()
        app.launch()

        let gear = app.buttons["home.settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()
        XCTAssertTrue(app.buttons["settings.restore"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["settings.refund"].exists, "The refund row only shows while Pro is owned")
        attachScreenshot("Settings", app)
    }

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
