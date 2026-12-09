import UIKit
import XCTest

/// An iPhone on its side: Home keeps a readable column, and the editor moves its bars to rails at the sides so the
/// image keeps the short height. A panel opens beside the image. Captures land in the ui-screenshots artifact.
@MainActor
final class LandscapeTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "The iPad pass runs IPadTests")
    }

    /// The simulator keeps its orientation from one test to the next, so every later test starts upright again.
    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    func testHomeAndEditorOnItsSide() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["home.photos"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["home.openFile"].isHittable, "Files is in reach on its side")
        attachScreenshot("Landscape Home")
        app.terminate()

        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        let canvas = app.descendants(matching: .any)["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 15))
        for identifier in [
            "tool.backdrop", "tool.crop", "tool.redact", "tool.draw", "tool.arrow", "tool.text", "export.copy",
            "editor.done",
        ] {
            XCTAssertTrue(app.buttons[identifier].isHittable, "\(identifier) is in reach on its side")
        }
        // The bars sit at the sides, so the image keeps most of the short height.
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(
            canvas.frame.height, min(window.width, window.height) * 0.7, "The image keeps the height: \(canvas.frame)")
        attachScreenshot("Landscape Canvas")

        app.buttons["tool.backdrop"].tap()
        let done = app.buttons["panel.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(canvas.isHittable, "The Backdrop panel opens beside the image, not over it")
        attachScreenshot("Landscape Backdrop")
        done.tap()

        // The Draw palette sits beside the image, and one finger draws on it.
        app.buttons["tool.draw"].tap()
        let drawSurface = app.descendants(matching: .any)["editor.drawSurface"].firstMatch
        XCTAssertTrue(drawSurface.waitForExistence(timeout: 5))
        let frame = drawSurface.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: frame.minX + frame.width * 0.15, dy: frame.minY + frame.height * 0.47))
            .press(
                forDuration: 0.2,
                thenDragTo: origin.withOffset(
                    CGVector(dx: frame.minX + frame.width * 0.6, dy: frame.minY + frame.height * 0.47)))
        XCTAssertTrue(app.descendants(matching: .any)["editor.stroke.0"].firstMatch.waitForExistence(timeout: 10))
        // The surface lies over the image and takes its touches, so it stands in for the canvas here.
        XCTAssertTrue(drawSurface.isHittable, "The Draw panel opens beside the image, not over it")
        attachScreenshot("Landscape Draw-pen")
        done.tap()

        // The words are typed on the note itself, and the picture keeps it above the keyboard. Done for the typing
        // sits at the top of the panel beside the image.
        app.buttons["tool.text"].tap()
        let surface = app.descendants(matching: .any)["editor.textSurface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5))
        let placeholder = app.descendants(matching: .any)["editor.note.0"].firstMatch
        XCTAssertTrue(placeholder.waitForExistence(timeout: 5), "Opening Text puts a note on the picture")
        attachScreenshot("Landscape Text")
        placeholder.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let field = app.descendants(matching: .any)["note.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "A tap on the note starts editing")
        // The text view selects the placeholder a beat after it takes the focus, so typing replaces it.
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        Thread.sleep(forTimeInterval: 0.8)
        field.typeText("Look here")
        // The simulator's first keyboard shows a slide-to-type tip over the screen.
        let tip = app.buttons["Continue"]
        if tip.waitForExistence(timeout: 1) { tip.tap() }
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 1, "The keyboard does not cover the note")
        }
        attachScreenshot("Landscape Text typing")
        app.buttons["note.doneTyping"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["editor.note.0"].firstMatch.waitForExistence(timeout: 5))
        done.tap()

        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(app.buttons["recent.0"].waitForExistence(timeout: 15), "Copy goes back to Home")
    }

    /// Several screenshots on its side: the strip is a column beside the tools, so the picture keeps the height.
    func testSeveralScreenshotsOnItsSide() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixtureSeveral", "-uitest"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        let thumbnail = app.descendants(matching: .any)["strip.image.2"].firstMatch
        XCTAssertTrue(thumbnail.waitForExistence(timeout: 15), "The strip shows on its side")
        app.buttons["tool.backdrop"].tap()
        let gradient = app.buttons["gradient.2"]
        XCTAssertTrue(gradient.waitForExistence(timeout: 5))
        gradient.tap()
        app.buttons["panel.done"].tap()
        XCTAssertTrue(thumbnail.waitForExistence(timeout: 5), "The strip comes back when the panel closes")
        XCTAssertTrue(thumbnail.isHittable, "The strip is in reach on its side")
        XCTAssertTrue(app.buttons["export.copy"].isHittable)
        attachScreenshot("Landscape Multi")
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
