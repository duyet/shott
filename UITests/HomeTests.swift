import XCTest

@MainActor
final class HomeTests: XCTestCase {
    /// A first-time user can open an image without granting any permission: both pickers sit on the first screen.
    func testHomeOffersPhotosAndFileOnLaunch() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest"]
        app.launch()

        let photos = app.buttons["home.photos"]
        let file = app.buttons["home.openFile"]
        XCTAssertTrue(photos.waitForExistence(timeout: 10))
        XCTAssertTrue(file.exists)
        XCTAssertTrue(photos.isHittable)
        XCTAssertTrue(file.isHittable)

        // Quickest first: Paste fills the top row, Photos and Files share the row under it.
        let paste = app.buttons["home.paste"]
        XCTAssertTrue(paste.exists)
        XCTAssertLessThan(paste.frame.maxY, photos.frame.minY)
        XCTAssertEqual(photos.frame.minY, file.frame.minY, accuracy: 1)
        XCTAssertLessThan(photos.frame.maxX, file.frame.minX)
        XCTAssertTrue(app.buttons["home.editLatest"].isHittable, "The latest screenshot stays one tap away")

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Home on launch"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
