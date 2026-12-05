import UIKit
import XCTest

/// The iPad pass: Home in a centered column, the editor with each tool's panel beside the image, and Copy, in light
/// and dark and on its side, then the App Store's iPad captures. CI runs only this class on a 13-inch iPad simulator.
/// Captures land in the ui-screenshots artifact, named "iPad ...".
@MainActor
final class IPadTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Runs in CI's iPad pass")
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    func testHomeAndEditorInLightAndDark() {
        let app = XCUIApplication()
        for appearance in ["light", "dark"] {
            app.launchArguments = ["-uitest", "-appearance", appearance]
            app.launch()
            XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 10), appearance)
            XCTAssertTrue(app.buttons["home.openFile"].isHittable, appearance)
            attachScreenshot("iPad Home \(appearance)")
            app.terminate()

            app.launchArguments = ["-fixture", "-uitest", "-appearance", appearance]
            app.launch()
            XCTAssertTrue(canvas(app).waitForExistence(timeout: 15), appearance)
            XCTAssertTrue(app.buttons["export.copy"].isHittable, appearance)
            attachScreenshot("iPad Canvas \(appearance)")
            app.buttons["tool.backdrop"].tap()
            XCTAssertTrue(app.buttons["panel.done"].waitForExistence(timeout: 5), appearance)
            attachScreenshot("iPad Backdrop \(appearance)")
            app.terminate()
        }
    }

    /// Each tool opens its panel in a column beside the image, so the image stays in reach. Then Copy goes back to
    /// Home with the edit in Recent.
    func testEachToolOpensBesideTheImageThenCopies() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15))

        for tool in ["backdrop", "crop", "redact", "arrow"] {
            let button = app.buttons["tool.\(tool)"]
            XCTAssertTrue(button.waitForExistence(timeout: 5), tool)
            button.tap()
            let done = app.buttons["panel.done"]
            XCTAssertTrue(done.waitForExistence(timeout: 5), tool)
            // Beside, not over: a sheet on iPad would sit centered on the image.
            XCTAssertLessThanOrEqual(
                canvas(app).frame.maxX, done.frame.minX, "The \(tool) panel opens beside the image, not over it")
            attachScreenshot("iPad Tool \(tool)")
            done.tap()
        }

        XCUIDevice.shared.orientation = .landscapeLeft
        // The bar moves while the iPad turns. A tap before it settles can miss.
        let redact = app.buttons["tool.redact"]
        let settled = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: redact)
        wait(for: [settled], timeout: 10)
        redact.tap()
        let done = app.buttons["panel.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(
            canvas(app).frame.maxX, done.frame.minX, "The Hide panel opens beside the image on its side")
        attachScreenshot("iPad Landscape Hide")
        done.tap()

        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(
            app.buttons["recent.0"].waitForExistence(timeout: 15), "Copy keeps the edit and goes back to Home")
        attachScreenshot("iPad Landscape Home recent")
    }

    // The App Store's 13-inch iPad slides (scripts/appstore_screens.py, set ipad-13), one capture per slide, named
    // "iPad Store <slide key>". Each mirrors the iPhone capture of its slide. The scan that hides private details on
    // open runs first in each, so the wand is idle in every capture.

    /// Beautiful, then Copy: a gradient with a raised shadow, ready to copy, then the Copied confirmation.
    func testStoreBeautifulThenCopy() {
        let app = launchFixture()
        app.buttons["tool.backdrop"].tap()
        let gradient = app.buttons["gradient.2"]
        XCTAssertTrue(gradient.waitForExistence(timeout: 5))
        // The column slides in beside the image. A tap read from a frame mid-slide lands on the next swatch.
        waitUntilStill(gradient)
        gradient.tap()
        wait(for: [expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: gradient)], timeout: 5)
        // The panel's column is tall enough on the iPad that the slider needs no scroll.
        let shadow = app.sliders["backdrop.slider.shadow"]
        XCTAssertTrue(shadow.waitForExistence(timeout: 5))
        shadow.adjust(toNormalizedSliderPosition: 0.85)
        app.buttons["panel.done"].tap()
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        attachScreenshot("iPad Store beautiful")

        copy.tap()
        // The confirmation lasts about a second. Wait for it, give the check its 0.45 seconds to draw, then grab the
        // screen, which does not wait for the app to idle.
        let deadline = Date().addingTimeInterval(10)
        while copy.exists, copy.label != "Copied", Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        XCTAssertEqual(copy.label, "Copied", "Copy confirms")
        Thread.sleep(forTimeInterval: 0.45)
        attachScreenshot("iPad Store copy")
        XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 10), "Copy goes back to Home")
    }

    /// The bundled wallpapers in the Image tab, the first one applied.
    func testStoreBackdrop() {
        let app = launchFixture()
        app.buttons["tool.backdrop"].tap()
        let image = app.buttons["Image"]
        XCTAssertTrue(image.waitForExistence(timeout: 5))
        image.tap()
        let wallpaper = app.buttons["wallpaper.meadow"]
        XCTAssertTrue(wallpaper.waitForExistence(timeout: 5))
        XCTAssertTrue(wallpaper.isSelected)
        attachScreenshot("iPad Store backdrop")
    }

    /// A box drawn over a line of text, with its bar next to it.
    func testStoreRedact() throws {
        let app = launchFixture()
        drag(app, in: try imageFrame(app), from: CGVector(dx: 0.02, dy: 0.155), to: CGVector(dx: 0.62, dy: 0.215))
        XCTAssertTrue(app.buttons["redact.scope"].waitForExistence(timeout: 10), "A drag on the image adds a box")
        XCTAssertTrue(app.sliders["redact.strength"].exists, "The bar is next to the box")
        attachScreenshot("iPad Store redact")
    }

    /// Two arrows, one bent, with the picked one's bar next to it.
    func testStoreArrow() {
        let app = launchFixture()
        app.buttons["tool.arrow"].tap()
        let done = app.buttons["panel.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        let surface = app.descendants(matching: .any)["editor.arrowSurface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5))
        drag(app, in: surface.frame, from: CGVector(dx: 0.2, dy: 0.42), to: CGVector(dx: 0.62, dy: 0.28))
        XCTAssertTrue(app.descendants(matching: .any)["editor.arrow.0"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["arrow.style.outline"].tap()
        app.buttons["arrow.tint.blue"].tap()
        app.buttons["arrow.style.double"].tap()
        drag(app, in: surface.frame, from: CGVector(dx: 0.8, dy: 0.72), to: CGVector(dx: 0.35, dy: 0.6))
        let second = app.descendants(matching: .any)["editor.arrow.1"].firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        app.buttons["arrow.style.bold"].tap()
        app.buttons["arrow.tint.coral"].tap()
        done.tap()
        let delete = app.buttons["arrow.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "The picked arrow keeps a bar next to it")
        let middle = second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.2, thenDragTo: middle.withOffset(CGVector(dx: 10, dy: 70)))
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "The bar comes back after the bend")
        attachScreenshot("iPad Store arrow")
    }

    /// Home with nothing in Recent: every way to open an image.
    func testStoreOpen() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-appearance", "light"]
        app.launch()
        XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 10))
        let recents = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "recent."))
        while recents.count > 0 {
            let count = recents.count
            app.buttons["recent.0"].press(forDuration: 1.0)
            let delete = app.buttons["Delete"]
            XCTAssertTrue(delete.waitForExistence(timeout: 5))
            delete.tap()
            let deadline = Date().addingTimeInterval(5)
            while recents.count == count, Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
            XCTAssertEqual(recents.count, count - 1, "Delete should remove the card")
            // The card leaves the accessibility tree before it has faded out.
            Thread.sleep(forTimeInterval: 1)
        }
        attachScreenshot("iPad Store open")
    }

    /// A screenshot with an email opens with the email hidden.
    func testStoreHidden() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-fixturePrivate", "-uitest"]
        app.launch()
        let toast = app.staticTexts["Hid 1 private detail"]
        XCTAssertTrue(toast.waitForExistence(timeout: 40), "Opening should hide the email")
        // Wait until the toast has finished sliding in.
        var frame = toast.frame
        for _ in 0..<10 {
            Thread.sleep(forTimeInterval: 0.15)
            if toast.frame == frame { break }
            frame = toast.frame
        }
        attachScreenshot("iPad Store hidden")
    }

    /// The editor in dark.
    func testStoreDark() {
        let app = launchFixture(appearance: "dark")
        XCTAssertTrue(app.buttons["export.copy"].isHittable)
        // The first-run hint covers the top of the picture for 3 seconds.
        let hint = app.staticTexts["Drag on the image to hide something"]
        XCTAssertTrue(hint.waitForNonExistence(timeout: 10), "The hint goes away")
        attachScreenshot("iPad Store dark")
    }

    /// Opens the fixture in the editor and waits until the scan on open is done, so the wand is idle.
    private func launchFixture(appearance: String = "light") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest", "-appearance", appearance]
        app.launch()
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15))
        let wand = app.buttons["editor.autoHide"]
        XCTAssertTrue(wand.waitForExistence(timeout: 5))
        let idle = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: wand)
        wait(for: [idle], timeout: 40)
        return app
    }

    /// Waits until the element stops moving.
    private func waitUntilStill(_ element: XCUIElement) {
        var frame = element.frame
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.15)
            if element.frame == frame { return }
            frame = element.frame
        }
    }

    /// The frame of the displayed image, in screen points, as in RedactFlowTests: the canvas fits the fixture with
    /// the editor's 24 point margin.
    private func imageFrame(_ app: XCUIApplication) throws -> CGRect {
        let predicate = NSPredicate(
            format: "identifier == %@ OR label BEGINSWITH %@ OR label == %@ OR identifier == %@",
            "editor.selection", "Drag to ", "Edited screenshot", "editor.canvas")
        let element = app.descendants(matching: .any).matching(predicate).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 5), "The canvas offers no selection area")
        let frame = element.frame
        let fixture = CGSize(width: 1179, height: 2556)
        if abs(frame.width / frame.height - fixture.width / fixture.height) < 0.02 { return frame }
        let scale = min((frame.width - 48) / fixture.width, (frame.height - 48) / fixture.height)
        let size = CGSize(width: fixture.width * scale, height: fixture.height * scale)
        return CGRect(
            x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height)
    }

    /// Drags across the image. Both points are fractions of the image, from its top-left corner.
    private func drag(_ app: XCUIApplication, in image: CGRect, from start: CGVector, to end: CGVector) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        func point(_ fraction: CGVector) -> XCUICoordinate {
            origin.withOffset(
                CGVector(dx: image.minX + fraction.dx * image.width, dy: image.minY + fraction.dy * image.height))
        }
        point(start).press(forDuration: 0.2, thenDragTo: point(end))
    }

    private func canvas(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["editor.canvas"].firstMatch
    }

    /// The screen, not the app: an app screenshot on its side comes out cut to the upright frame. The screen's image is
    /// turned only by its orientation flag, which the saved PNG drops, so it is drawn upright first.
    private func attachScreenshot(_ name: String) {
        let screen = XCUIScreen.main.screenshot().image
        let format = UIGraphicsImageRendererFormat()
        format.scale = screen.scale
        let upright = UIGraphicsImageRenderer(size: screen.size, format: format).image { _ in screen.draw(at: .zero) }
        let attachment = XCTAttachment(image: upright)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
