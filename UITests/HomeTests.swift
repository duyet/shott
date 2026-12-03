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
        XCTAssertTrue(app.buttons["home.editLatest"].isHittable, "The latest screenshot stays one tap away")

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Home on launch"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Paste only shows while there is an image to paste, and then it comes first, above Photos and Files.
    /// The runner writes the pasteboard; only reading it raises the paste prompt.
    func testPasteShowsOnlyWithAnImageOnTheClipboard() {
        UIPasteboard.general.items = []
        let app = XCUIApplication()
        app.launchArguments += ["-uitest"]
        app.launch()
        let photos = app.buttons["home.photos"]
        XCTAssertTrue(photos.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["home.paste"].exists, "An empty clipboard should hide Paste")
        app.terminate()

        UIPasteboard.general.image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.systemPink.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        app.launch()
        let paste = app.buttons["home.paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 10), "An image on the clipboard should show Paste")
        XCTAssertLessThan(paste.frame.maxY, app.buttons["home.photos"].frame.minY)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Home with an image to paste"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
