import XCTest

@MainActor
final class BackdropPhotoTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A long press on a picked photo in Backdrop > Image offers Delete Photo, and choosing it removes the tile.
    func testHoldingAPickedPhotoDeletesIt() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-fixturePhoto", "-uitest"]
        app.launch()

        let backdrop = app.buttons["tool.backdrop"]
        XCTAssertTrue(backdrop.waitForExistence(timeout: 15))
        backdrop.tap()
        let image = app.buttons["Image"]
        XCTAssertTrue(image.waitForExistence(timeout: 5))
        image.tap()

        let photo = app.buttons["backdrop.photo.0"]
        XCTAssertTrue(photo.waitForExistence(timeout: 5), "The fixture photo should be listed after Your photo")

        photo.press(forDuration: 1.0)
        let delete = app.buttons["Delete Photo"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "A long press should open the photo's menu")
        attachScreenshot("Backdrop photo menu", app)
        delete.tap()

        let gone = NSPredicate(format: "exists == false")
        let removed = XCTNSPredicateExpectation(predicate: gone, object: photo)
        XCTAssertEqual(XCTWaiter().wait(for: [removed], timeout: 5), .completed, "Delete Photo should remove the tile")
        attachScreenshot("Backdrop photo deleted", app)
    }

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
