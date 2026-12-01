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

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Home on launch"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
