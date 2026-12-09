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

        for tool in ["backdrop", "crop", "redact", "draw", "arrow", "text"] {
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

    /// The Text tool beside the image: a tap adds a note, and its words are typed in a field at the top of the panel,
    /// clear of the keyboard.
    func testTextBesideTheImage() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15))
        app.buttons["tool.text"].tap()
        let placeholder = app.descendants(matching: .any)["editor.note.0"].firstMatch
        XCTAssertTrue(placeholder.waitForExistence(timeout: 5), "Opening Text puts a note on the picture")
        placeholder.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let field = app.descendants(matching: .any)["note.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "A tap on the note starts editing")
        // The field selects the placeholder a beat after it takes the focus, so typing replaces it.
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        Thread.sleep(forTimeInterval: 0.8)
        field.typeText("Look here")
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 1, "The keyboard does not cover the field")
        }
        attachScreenshot("iPad Text typing")
        app.buttons["note.doneTyping"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["editor.note.0"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["panel.done"].tap()
        XCTAssertTrue(app.buttons["note.delete"].waitForExistence(timeout: 5), "The note keeps a bar next to it")
        attachScreenshot("iPad Text")
    }

    // The App Store's 13-inch iPad slides (scripts/appstore_screens.py, set ipad-13), one capture per slide, named
    // "iPad Store <slide key>". Each mirrors the iPhone capture of its slide. The scan that hides private details on
    // open runs first in each, so the wand is idle in every capture.

    /// Beautiful, then Copy: the first gradient, which the Backdrop tool applies, with a raised shadow, ready to copy,
    /// then the Copied confirmation. The iPhone capture picks the third gradient; on the iPad a tap on that swatch
    /// selected the fourth (CI runs 47521196000 and 47524505162), so this one keeps the gradient the tool applies.
    func testStoreBeautifulThenCopy() throws {
        let app = launchFixture()
        app.buttons["tool.backdrop"].tap()
        let gradient = app.buttons["gradient.0"]
        XCTAssertTrue(gradient.waitForExistence(timeout: 5))
        XCTAssertTrue(gradient.isSelected, "The Backdrop tool applies the first gradient")
        // The panel's column is tall enough on the iPad that the slider needs no scroll.
        let shadow = app.sliders["backdrop.slider.shadow"]
        XCTAssertTrue(shadow.waitForExistence(timeout: 5))
        shadow.adjust(toNormalizedSliderPosition: 0.85)
        app.buttons["panel.done"].tap()
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        attachScreenshot("iPad Store beautiful")

        copy.tap()
        // The confirmation shows for about a second, then the editor fades to Home, and a query for the button's
        // label took long enough to miss it (CI run 47528179931). A screen grab does not wait for the app, so grab
        // frames for a while and keep the one where the coral check is most drawn.
        var best: (image: UIImage, coral: Int)?
        let end = Date().addingTimeInterval(3)
        while Date() < end {
            let image = XCUIScreen.main.screenshot().image
            let coral = coralPixels(in: image)
            if coral > (best?.coral ?? 0) { best = (image, coral) }
        }
        let confirmation = try XCTUnwrap(best, "The Copied check showed")
        attach(confirmation.image, "iPad Store copy")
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

    /// A note typed with the Text tool, with its bar next to it.
    func testStoreText() {
        let app = launchFixture()
        app.buttons["tool.text"].tap()
        let placeholder = app.descendants(matching: .any)["editor.note.0"].firstMatch
        XCTAssertTrue(placeholder.waitForExistence(timeout: 5), "Opening Text puts a note on the picture")
        placeholder.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let field = app.descendants(matching: .any)["note.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "A tap on the note starts editing")
        // The field selects the placeholder a beat after it takes the focus, so typing replaces it.
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        Thread.sleep(forTimeInterval: 0.8)
        field.typeText("Look here")
        // The simulator's first keyboard shows a slide-to-type tip over the screen.
        let tip = app.buttons["Continue"]
        if tip.waitForExistence(timeout: 1) { tip.tap() }
        app.buttons["note.doneTyping"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["editor.note.0"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["panel.done"].tap()
        XCTAssertTrue(app.buttons["note.delete"].waitForExistence(timeout: 5), "The note keeps a bar next to it")
        attachScreenshot("iPad Store text")
    }

    /// A pen line and a marker highlight, with Draw's palette beside the image.
    func testStoreDraw() {
        let app = launchFixture()
        app.buttons["tool.draw"].tap()
        XCTAssertTrue(app.buttons["panel.done"].waitForExistence(timeout: 5))
        let surface = app.descendants(matching: .any)["editor.drawSurface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5))
        drag(app, in: surface.frame, from: CGVector(dx: 0.1, dy: 0.47), to: CGVector(dx: 0.6, dy: 0.47))
        app.buttons["draw.mode.marker"].tap()
        drag(app, in: surface.frame, from: CGVector(dx: 0.08, dy: 0.3), to: CGVector(dx: 0.62, dy: 0.3))
        XCTAssertTrue(
            app.descendants(matching: .any)["editor.stroke.1"].firstMatch.waitForExistence(timeout: 10),
            "Each drag draws a line")
        attachScreenshot("iPad Store draw")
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
        // It leaves the accessibility tree before it has faded out (CI run 47540710225).
        Thread.sleep(forTimeInterval: 1)
        attachScreenshot("iPad Store dark")
    }

    /// Several screenshots on an iPad: the strip and its layout controls sit above the bar, in light and dark.
    func testSeveralScreenshots() {
        let app = XCUIApplication()
        for appearance in ["light", "dark"] {
            app.launchArguments = ["-fixtureSeveral", "-uitest", "-appearance", appearance]
            app.launch()
            let thumbnail = app.descendants(matching: .any)["strip.image.2"].firstMatch
            XCTAssertTrue(thumbnail.waitForExistence(timeout: 15), appearance)
            app.buttons["tool.backdrop"].tap()
            let gradient = app.buttons["gradient.2"]
            XCTAssertTrue(gradient.waitForExistence(timeout: 5), appearance)
            gradient.tap()
            app.buttons["panel.done"].tap()
            XCTAssertTrue(thumbnail.waitForExistence(timeout: 5), appearance)
            app.buttons["strip.layout"].tap()
            XCTAssertTrue(app.buttons["layout.style.grid"].waitForExistence(timeout: 5), appearance)
            app.buttons["layout.style.grid"].tap()
            attachScreenshot("iPad Multi \(appearance)")
            app.terminate()
        }
    }

    /// Opens the fixture in the editor and waits until the scan on open is done: Find private in the Hide panel is
    /// idle again. Then the bare editor.
    private func launchFixture(appearance: String = "light") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest", "-appearance", appearance]
        app.launch()
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15))
        app.buttons["tool.redact"].tap()
        let find = app.buttons["redact.auto"]
        XCTAssertTrue(find.waitForExistence(timeout: 5))
        let idle = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: find)
        wait(for: [idle], timeout: 40)
        app.buttons["panel.done"].tap()
        XCTAssertTrue(app.buttons["panel.done"].waitForNonExistence(timeout: 5))
        return app
    }

    /// How many pixels in the middle of the screen, where the Copied confirmation sits, are its coral check.
    private func coralPixels(in image: UIImage) -> Int {
        guard let screen = image.cgImage else { return 0 }
        let (width, height) = (screen.width / 3, screen.height / 3)
        let third = CGRect(x: width, y: height, width: width, height: height)
        guard let middle = screen.cropping(to: third) else { return 0 }
        let side = 200
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(middle, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        // Theme.accent, #FF6B4A. A faded check, mid-way to Home, is too pale to count.
        return stride(from: 0, to: pixels.count, by: 4).filter { i in
            let red = Int(pixels[i]), green = Int(pixels[i + 1]), blue = Int(pixels[i + 2])
            return abs(red - 0xFF) < 30 && abs(green - 0x6B) < 30 && abs(blue - 0x4A) < 30
        }.count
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
        attach(XCUIScreen.main.screenshot().image, name)
    }

    private func attach(_ screen: UIImage, _ name: String) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = screen.scale
        let upright = UIGraphicsImageRenderer(size: screen.size, format: format).image { _ in screen.draw(at: .zero) }
        let attachment = XCTAttachment(image: upright)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
