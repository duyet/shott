import UIKit
import XCTest

@MainActor
final class HomeTests: XCTestCase {
    /// A first-time user can open an image without granting any permission: both pickers sit on the first screen, in
    /// the dock at the bottom, where the thumb is.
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
        let middle = app.windows.firstMatch.frame.midY
        XCTAssertGreaterThan(photos.frame.minY, middle, "Photos sits in the lower half, in reach of the thumb")
        XCTAssertGreaterThan(file.frame.minY, middle, "Files sits in the lower half, in reach of the thumb")
        XCTAssertFalse(app.buttons["home.editLatest"].exists, "Home has no Edit latest card")

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Home on launch"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The wide Paste card shows only while there is an image to paste, under Photos and Files at the bottom edge, so
    /// its button is where Copy is in the editor. With nothing to paste, the dock is only Photos and Files.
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
        XCTAssertTrue(photos.isHittable, "With nothing to paste, Photos stays in reach")
        XCTAssertTrue(app.buttons["home.openFile"].isHittable, "With nothing to paste, Files stays in reach")
        app.terminate()

        UIPasteboard.general.image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.systemPink.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        app.launchArguments = ["-uitest", "-appearance", "light"]
        app.launch()
        let paste = app.buttons["home.paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 10), "An image on the clipboard should show Paste")
        XCTAssertFalse(app.buttons["home.editLatest"].exists, "Home has no Edit latest card")
        let file = app.buttons["home.openFile"]
        XCTAssertTrue(photos.isHittable)
        XCTAssertTrue(file.isHittable)
        XCTAssertTrue(paste.isHittable)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(photos.frame.minY, window.midY, "Photos sits in the lower half")
        XCTAssertGreaterThan(file.frame.minY, window.midY, "Files sits in the lower half")
        XCTAssertGreaterThan(paste.frame.minY, photos.frame.maxY, "Paste sits under Photos and Files")
        XCTAssertGreaterThan(paste.frame.midX, window.midX, "Paste sits bottom right, where Copy is in the editor")
        attach(app, "Home with an image to paste")
        attach(app, "OneThumb-home")
        app.terminate()

        app.launchArguments = ["-uitest", "-appearance", "dark"]
        app.launch()
        XCTAssertTrue(paste.waitForExistence(timeout: 10), "Paste shows in dark too")
        attach(app, "OneThumb-home dark")
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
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
