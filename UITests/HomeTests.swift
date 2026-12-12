import UIKit
import XCTest

@MainActor
final class HomeTests: XCTestCase {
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
        assertPasteReads(paste, in: app, "light")
        attach(app, "Home with an image to paste")
        attach(app, "OneThumb-home")
        app.terminate()

        app.launchArguments = ["-uitest", "-appearance", "dark"]
        app.launch()
        XCTAssertTrue(paste.waitForExistence(timeout: 10), "Paste shows in dark too")
        assertPasteReads(paste, in: app, "dark")
        attach(app, "OneThumb-home dark")
    }

    /// Paste is a peach capsule with dark words in both appearances. The system's own paste button keeps a white
    /// label, which does not read on the peach.
    private func assertPasteReads(_ paste: XCUIElement, in app: XCUIApplication, _ appearance: String) {
        let screen = app.screenshot().image
        guard let image = screen.cgImage else { return XCTFail("No screenshot") }
        let scale = CGFloat(image.width) / app.windows.firstMatch.frame.width
        let frame = paste.frame.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        guard let capsule = image.cropping(to: frame) else { return XCTFail("Paste is off the screen") }
        let (width, height) = (capsule.width, capsule.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(capsule, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var (ink, white, peach) = (0, 0, 0)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let (red, green, blue) = (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
            if max(red, green, blue) < 70 { ink += 1 }
            if min(red, green, blue) > 240 { white += 1 }
            // Theme.accentSoft, #F6AE96 and #EFA188 in dark.
            if red > 220, abs(green - 0xA8) < 24, abs(blue - 0x8F) < 24 { peach += 1 }
        }
        let total = width * height
        XCTAssertGreaterThan(peach, total / 3, "Paste is a peach capsule in \(appearance)")
        XCTAssertGreaterThan(ink, total / 100, "Paste's words are the dark ink in \(appearance)")
        XCTAssertEqual(white, 0, "Paste has no white words in \(appearance)")
        let attachment = XCTAttachment(image: UIImage(cgImage: capsule, scale: screen.scale, orientation: .up))
        attachment.name = "Paste capsule \(appearance)"
        attachment.lifetime = .keepAlways
        add(attachment)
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
