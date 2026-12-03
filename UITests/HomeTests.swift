import UIKit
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

        XCTAssertEqual(photos.frame.minY, file.frame.minY, accuracy: 1)
        XCTAssertLessThan(photos.frame.maxX, file.frame.minX)
        XCTAssertTrue(
            app.buttons["home.editLatest"].exists || app.buttons["home.paste"].exists,
            "The top card opens the clipboard or the latest screenshot in one tap")

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Home on launch"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The top card is Paste while there is an image to paste and Edit latest otherwise, always above Photos and Files.
    /// The runner writes the pasteboard; only reading it raises the paste prompt.
    func testPasteShowsOnlyWithAnImageOnTheClipboard() {
        UIPasteboard.general.items = []
        let app = XCUIApplication()
        app.launchArguments += ["-uitest"]
        app.launch()
        let photos = app.buttons["home.photos"]
        XCTAssertTrue(photos.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["home.paste"].exists, "An empty clipboard should hide Paste")
        XCTAssertTrue(app.buttons["home.editLatest"].isHittable, "With nothing to paste, the top card edits the latest")
        app.terminate()

        UIPasteboard.general.image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.systemPink.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        app.launch()
        let paste = app.buttons["home.paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 10), "An image on the clipboard should show Paste")
        XCTAssertFalse(app.buttons["home.editLatest"].exists, "Paste takes the top card's place")
        XCTAssertLessThan(paste.frame.maxY, app.buttons["home.photos"].frame.minY)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Home with an image to paste"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
