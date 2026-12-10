import XCTest

/// "Edit in Shott" from the Photos share sheet opens the same editor as the app, and Copy keeps the edit in Recent.
@MainActor
final class ShareExtensionTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testEditInShottFromPhotosOpensTheFullEditor() throws {
        // Launch once so the system registers the extension, and reset the shared settings.
        let shott = XCUIApplication()
        shott.launchArguments = ["-uitest"]
        shott.launch()
        shott.terminate()

        // A run that failed halfway leaves Photos in its photo viewer, and a retry would find no grid.
        let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
        photos.terminate()
        photos.launch()
        // First launch shows What's New, and sometimes a prompt after it.
        let continueButton = photos.buttons["Continue"]
        if continueButton.waitForExistence(timeout: 10) { continueButton.tap() }
        for label in ["Not Now", "OK", "Continue"] where photos.buttons[label].waitForExistence(timeout: 3) {
            photos.buttons[label].tap()
        }
        // Photos asks to send notifications; the alert belongs to SpringBoard.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let dontAllow = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Don")).firstMatch
        if dontAllow.waitForExistence(timeout: 5) { dontAllow.tap() }
        attach("1 Photos", photos)

        // The newest photo, the screenshot CI added, is the last in the library grid.
        let images = photos.images.matching(NSPredicate(format: "label BEGINSWITH %@", "Photo"))
        XCTAssertTrue(images.firstMatch.waitForExistence(timeout: 15), "Photos shows no photo")
        // Photos' grid tiles report themselves as not hittable, so tap the tile's center.
        images.element(boundBy: images.count - 1).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let share = photos.buttons["Share"]
        XCTAssertTrue(share.waitForExistence(timeout: 10), "The photo has no Share button")
        share.tap()
        attach("2 Share sheet", photos)

        let action = photos.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Edit in Shott")).firstMatch
        if !action.waitForExistence(timeout: 5) || !action.isHittable {
            photos.swipeUp()
        }
        XCTAssertTrue(action.waitForExistence(timeout: 10), "The share sheet has no Edit in Shott")
        attach("3 Edit in Shott listed", photos)
        action.tap()

        // The extension's UI is hosted by Photos. It does not run under -uitest, so its dock is folded, as it is for
        // everyone: the picture and the action row show first, and a tap on the page around the picture brings the
        // dock up.
        let redact = photos.descendants(matching: .any)["tool.redact"].firstMatch
        XCTAssertTrue(
            photos.descendants(matching: .any)["editor.canvas"].firstMatch.waitForExistence(timeout: 20),
            "Edit in Shott did not open the editor")
        XCTAssertTrue(photos.descendants(matching: .any)["export.copy"].firstMatch.exists, "Copy is on screen at rest")
        XCTAssertFalse(redact.exists, "The dock starts folded in the extension")
        attach("4 Editor in the share sheet at rest", photos)
        photos.tapMargin()
        XCTAssertTrue(redact.waitForExistence(timeout: 10), "A tap on the page around the picture shows the dock")
        for tool in ["tool.backdrop", "tool.crop", "tool.draw", "tool.arrow", "export.copy", "editor.done"] {
            XCTAssertTrue(photos.descendants(matching: .any)[tool].firstMatch.exists, "\(tool) is missing")
        }
        attach("4 Editor in the share sheet", photos)

        // The wallpapers live in the app's bundle only; the extension reads them from its containing app.
        let element = { (id: String) in photos.descendants(matching: .any)[id].firstMatch }
        XCTAssertTrue(photos.openTool("backdrop"), "The Backdrop tool did not open in the extension")
        let imageTab = photos.buttons["Image"]
        XCTAssertTrue(imageTab.waitForExistence(timeout: 10), "The Backdrop panel has no Image tab")
        imageTab.tap()
        let wallpaper = photos.buttons["wallpaper.sorbet"]
        XCTAssertTrue(wallpaper.waitForExistence(timeout: 10), "The extension lists no wallpapers")
        wallpaper.tap()
        XCTAssertTrue(wallpaper.isSelected, "The wallpaper was not picked in the extension")
        attach("Share-sheet-wallpaper", photos)
        XCTAssertTrue(photos.closeTool("backdrop"), "A tap on the open Backdrop tool did not put it away")
        XCTAssertTrue(element("export.copy").waitForExistence(timeout: 10), "The editor did not return after the tool")

        photos.descendants(matching: .any)["export.copy"].firstMatch.tap()
        XCTAssertTrue(redact.waitForNonExistence(timeout: 15), "Edit in Shott did not close after Copy")
        attach("5 Copied from the share sheet", photos)

        // The copied edit is in the app's Recent. A launch without -uitest shows the usage consent card, which
        // pushes the Recent grid below the screen, where its lazy tiles are not built. Answer it first.
        shott.launchArguments = []
        shott.launch()
        let decline = shott.buttons["consent.decline"]
        if decline.waitForExistence(timeout: 5) { decline.tap() }
        XCTAssertTrue(shott.buttons["recent.0"].waitForExistence(timeout: 10), "The edit is not in Recent")
        attach("6 Recent in the app", shott)
    }

    private func attach(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
