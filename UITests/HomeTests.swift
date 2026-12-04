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
        XCTAssertFalse(app.buttons["home.editLatest"].exists, "Home has no Edit latest card")

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Home on launch"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The wide Paste card shows only while there is an image to paste, above Photos and Files. With nothing to paste,
    /// Photos and Files come first.
    /// The runner writes the pasteboard; only reading it raises the paste prompt.
    func testPasteShowsOnlyWithAnImageOnTheClipboard() {
        UIPasteboard.general.items = []
        let app = XCUIApplication()
        app.launchArguments += ["-uitest"]
        app.launch()
        let photos = app.buttons["home.photos"]
        XCTAssertTrue(photos.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["home.paste"].exists, "An empty clipboard should hide Paste")
        XCTAssertFalse(app.buttons["home.editLatest"].exists, "Home has no Edit latest card")
        XCTAssertTrue(photos.isHittable, "With nothing to paste, Photos comes first")
        XCTAssertTrue(app.buttons["home.openFile"].isHittable, "With nothing to paste, Files comes first")
        app.terminate()

        UIPasteboard.general.image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.systemPink.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        app.launch()
        let paste = app.buttons["home.paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 10), "An image on the clipboard should show Paste")
        XCTAssertFalse(app.buttons["home.editLatest"].exists, "Home has no Edit latest card")
        XCTAssertTrue(app.buttons["home.photos"].isHittable)
        XCTAssertTrue(app.buttons["home.openFile"].isHittable)
        XCTAssertLessThan(paste.frame.maxY, app.buttons["home.photos"].frame.minY)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Home with an image to paste"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Copy puts the finished picture on the clipboard. Home must not offer to paste it back as a new screenshot.
    func testHomeDoesNotOfferToPasteTheImageShottJustCopied() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 15))
        copy.tap()
        XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["home.paste"].exists, "Shott's own copy should not show Paste")
    }
}
