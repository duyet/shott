import UIKit
import XCTest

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
            XCTAssertTrue(app.openTool("backdrop"), appearance)
            attachScreenshot("iPad Backdrop \(appearance)")
            app.terminate()
        }
    }

    func testEachToolOpensInTheDockThenCopies() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15))

        for tool in ["backdrop", "crop", "redact", "draw", "arrow", "text"] {
            let button = app.buttons["tool.\(tool)"]
            XCTAssertTrue(button.waitForExistence(timeout: 5), tool)
            XCTAssertTrue(app.openTool(tool), tool)
            let tray = app.tray
            XCTAssertTrue(tray.waitForExistence(timeout: 5), tool)
            let middle = app.windows.firstMatch.frame.midX
            // The tray's frame is the union of what it holds, which sits off its card by half the scroll view's
            // inner padding, so it only shows the tray is not in a side column. The tool row under it, which spans
            // the dock card, shows the centering.
            XCTAssertEqual(tray.frame.midX, middle, accuracy: 12, "The \(tool) tray is in the dock: \(tray.frame)")
            if tool != "text" {
                XCTAssertTrue(app.buttons["tool.redact"].isHittable, "The tools stay in reach with \(tool) open")
                // The row runs from Backdrop to Add, its seventh tool since issue #48: an iPad's dock holds all seven.
                let row = app.buttons["tool.backdrop"].frame.union(app.buttons["tool.add"].frame)
                XCTAssertEqual(row.midX, middle, accuracy: 2, "The dock is centered with \(tool) open: \(row)")
            }
            attachScreenshot("iPad Tool \(tool)")
            if tool == "text" { app.finishTyping() }
            XCTAssertTrue(app.closeTool(tool), tool)
        }

        XCUIDevice.shared.orientation = .landscapeLeft
        // The bar moves while the iPad turns. A tap before it settles can miss.
        let redact = app.buttons["tool.redact"]
        let settled = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: redact)
        wait(for: [settled], timeout: 10)
        XCTAssertTrue(app.openTool("redact"))
        let tray = app.tray
        XCTAssertTrue(tray.waitForExistence(timeout: 5))
        XCTAssertTrue(app.windows.firstMatch.frame.contains(tray.frame), "The Hide tray is whole on its side")
        XCTAssertTrue(redact.isHittable, "The tools stay in reach on its side")
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(
            canvas(app).frame.height, min(window.width, window.height) * 0.7,
            "On its side the picture keeps the height: \(canvas(app).frame)")
        attachScreenshot("iPad Landscape Hide")
        XCTAssertTrue(app.closeTool("redact"))

        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(
            app.buttons["recent.0"].waitForExistence(timeout: 15), "Copy keeps the edit and goes back to Home")
        attachScreenshot("iPad Landscape Home recent")
    }

    func testTextBesideTheImage() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("text"), "Opening Text starts the typing")
        let placeholder = app.descendants(matching: .any)["editor.note.0"].firstMatch
        XCTAssertTrue(placeholder.waitForExistence(timeout: 5), "Opening Text puts a note on the picture")
        let field = app.descendants(matching: .any)["note.field"].firstMatch
        XCTAssertTrue(field.exists, "The note is typed on the canvas")
        // The text view selects the placeholder a beat after it takes the focus, so typing replaces it.
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        Thread.sleep(forTimeInterval: 0.8)
        field.typeText("Look here")
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 1, "The keyboard does not cover the note")
        }
        attachScreenshot("iPad Text typing")
        app.finishTyping()
        XCTAssertTrue(app.descendants(matching: .any)["editor.note.0"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.buttons["note.delete"].waitForExistence(timeout: 5), "The note stays picked, with its options")
        attachScreenshot("iPad Text")
    }

    func testOneThumbHasNoSheet() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15))
        // Backdrop adds no element over the picture, so the canvas answers a touch with the tool open. A sheet would
        // sit over it.
        XCTAssertTrue(app.openTool("backdrop"))
        XCTAssertTrue(canvas(app).isHittable, "The picture is in reach with a tool open: no sheet over it")
        for identifier in [
            "tool.backdrop", "tool.crop", "tool.redact", "tool.draw", "tool.arrow", "tool.text", "export.copy",
            "editor.done",
        ] {
            XCTAssertTrue(app.buttons[identifier].isHittable, "\(identifier) stays in reach with a tool open")
        }
        XCTAssertTrue(app.tray.exists, "The options are in the dock's tray")
        attachScreenshot("iPad OneThumb")
    }

    // The App Store's 13-inch iPad slides (scripts/appstore_screens.py, set ipad-13), one capture per slide, named
    // "iPad Store <slide key>". Each mirrors the iPhone capture of its slide. The scan that hides private details on
    // open runs first in each, so the wand is idle in every capture.

    /// Beautiful, then Copy: the first gradient, which the Backdrop tool applies, with a raised shadow, ready to copy,
    /// then the Copied confirmation. The iPhone capture picks the third gradient; on the iPad a tap on that swatch
    /// selected the fourth (CI runs 47521196000 and 47524505162), so this one keeps the gradient the tool applies.
    func testStoreBeautifulThenCopy() throws {
        // -copiedHold keeps the confirmation up for 4 seconds: a tap returns when the app is idle, which on a busy
        // runner was after the 1 second check had gone (CI run 49022839435).
        let app = launchFixture(extra: ["-copiedHold"])
        XCTAssertTrue(app.openTool("backdrop"))
        let gradient = app.buttons["gradient.0"]
        XCTAssertTrue(gradient.waitForExistence(timeout: 5))
        XCTAssertTrue(gradient.isSelected, "The Backdrop tool applies the first gradient")
        app.expandOptions("backdrop.advanced")
        let shadow = app.sliders["backdrop.slider.shadow"]
        XCTAssertTrue(shadow.waitForExistence(timeout: 5))
        app.revealInTray(shadow)
        shadow.adjust(toNormalizedSliderPosition: 0.85)
        XCTAssertTrue(app.closeTool("backdrop"))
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

    func testStoreBackdrop() {
        let app = launchFixture()
        XCTAssertTrue(app.openTool("backdrop"))
        let wallpaper = app.buttons["wallpaper.meadow"]
        XCTAssertTrue(wallpaper.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["gradient.0"].waitUntilSelected(timeout: 5), "A new backdrop starts on Ocean")
        app.tapSwatch("wallpaper.meadow")
        XCTAssertTrue(wallpaper.waitUntilSelected(timeout: 5), "A tap picks the wallpaper")
        XCTAssertTrue(app.closeTool("backdrop"))
        XCTAssertTrue(app.openTool("backdrop"))
        XCTAssertTrue(wallpaper.waitForExistence(timeout: 5))
        XCTAssertTrue(wallpaper.isHittable, "The row opens on the picked wallpaper, in view")
        attachScreenshot("iPad Store backdrop")
    }

    func testStoreRedact() throws {
        let app = launchFixture()
        drag(app, in: try imageFrame(app), from: CGVector(dx: 0.02, dy: 0.155), to: CGVector(dx: 0.62, dy: 0.215))
        XCTAssertTrue(app.buttons["redact.scope"].waitForExistence(timeout: 10), "A drag on the image adds a box")
        XCTAssertTrue(app.buttons["redact.style.blur"].isSelected, "The tray shows the box's style")
        XCTAssertTrue(app.buttons["redact.delete"].exists, "The tray can delete the box")
        attachScreenshot("iPad Store redact")
    }

    func testStoreArrow() {
        let app = launchFixture()
        XCTAssertTrue(app.openTool("arrow"))
        let surface = app.descendants(matching: .any)["editor.arrowSurface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5))
        drag(app, in: surface.frame, from: CGVector(dx: 0.2, dy: 0.42), to: CGVector(dx: 0.62, dy: 0.28))
        XCTAssertTrue(app.descendants(matching: .any)["editor.arrow.0"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["arrow.style.outline"].tap()
        app.buttons["arrow.tint.blue"].tap()
        app.buttons["arrow.style.double"].tap()
        drag(app, in: surface.frame, from: CGVector(dx: 0.85, dy: 0.55), to: CGVector(dx: 0.35, dy: 0.5))
        let second = app.descendants(matching: .any)["editor.arrow.1"].firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        app.buttons["arrow.style.bold"].tap()
        app.buttons["arrow.tint.coral"].tap()
        XCTAssertTrue(app.closeTool("arrow"))
        second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let delete = app.buttons["arrow.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "The picked arrow shows its options in the tray")
        let middle = second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.2, thenDragTo: middle.withOffset(CGVector(dx: 10, dy: 50)))
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "The arrow stays picked after the bend")
        attachScreenshot("iPad Store arrow")
    }

    func testStoreText() {
        let app = launchFixture()
        XCTAssertTrue(app.openTool("text"), "Opening Text starts the typing")
        let placeholder = app.descendants(matching: .any)["editor.note.0"].firstMatch
        XCTAssertTrue(placeholder.waitForExistence(timeout: 5), "Opening Text puts a note on the picture")
        let field = app.descendants(matching: .any)["note.field"].firstMatch
        XCTAssertTrue(field.exists, "The note is typed on the canvas")
        // The text view selects the placeholder a beat after it takes the focus, so typing replaces it.
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        Thread.sleep(forTimeInterval: 0.8)
        field.typeText("Look here")
        // The simulator's first keyboard shows a slide-to-type tip over the screen.
        let tip = app.buttons["Continue"]
        if tip.waitForExistence(timeout: 1) { tip.tap() }
        app.finishTyping()
        XCTAssertTrue(app.descendants(matching: .any)["editor.note.0"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.buttons["note.delete"].waitForExistence(timeout: 5), "The note stays picked, with its options")
        attachScreenshot("iPad Store text")
    }

    func testStoreDraw() {
        let app = launchFixture()
        XCTAssertTrue(app.openTool("draw"))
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

    func testStoreHidden() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-fixturePrivate", "-uitest"]
        app.launch()
        let toast = app.staticTexts["Hid 1 private detail"]
        XCTAssertTrue(toast.waitForExistence(timeout: 40), "Opening should hide the email")
        // The notice goes after about 2 seconds, so the capture comes at once. Reading its frame again found it gone
        // (CI run 49022839435), and animations are off under -uitest, so nothing is left to settle.
        attachScreenshot("iPad Store hidden")
    }

    func testStoreDark() {
        let app = launchFixture(appearance: "dark")
        XCTAssertTrue(app.buttons["export.copy"].isHittable)
        // The first-run hint covers the top of the picture for 3 seconds.
        let hint = app.staticTexts["Tap a word or drag to hide. Hold for a menu. Tools has more."]
        XCTAssertTrue(hint.waitForNonExistence(timeout: 10), "The hint goes away")
        // It leaves the accessibility tree before it has faded out (CI run 47540710225).
        Thread.sleep(forTimeInterval: 1)
        attachScreenshot("iPad Store dark")
    }

    func testSeveralScreenshots() {
        let app = XCUIApplication()
        for appearance in ["light", "dark"] {
            app.launchArguments = ["-fixtureSeveral", "-uitest", "-appearance", appearance]
            app.launch()
            let thumbnail = app.descendants(matching: .any)["strip.image.2"].firstMatch
            XCTAssertTrue(thumbnail.waitForExistence(timeout: 15), appearance)
            XCTAssertTrue(app.openTool("backdrop"), appearance)
            let gradient = app.buttons["gradient.2"]
            XCTAssertTrue(gradient.waitForExistence(timeout: 5), appearance)
            gradient.tap()
            XCTAssertTrue(app.closeTool("backdrop"), appearance)
            XCTAssertTrue(thumbnail.waitForExistence(timeout: 5), appearance)
            app.buttons["strip.layout"].tap()
            XCTAssertTrue(app.buttons["layout.style.grid"].waitForExistence(timeout: 5), appearance)
            app.buttons["layout.style.grid"].tap()
            attachScreenshot("iPad Multi \(appearance)")
            app.terminate()
        }
    }

    private func launchFixture(appearance: String = "light", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest", "-appearance", appearance] + extra
        app.launch()
        XCTAssertTrue(canvas(app).waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("redact"))
        let find = app.buttons["redact.auto"]
        XCTAssertTrue(find.waitForExistence(timeout: 5))
        let idle = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: find)
        wait(for: [idle], timeout: 40)
        XCTAssertTrue(app.closeTool("redact"))
        return app
    }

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
