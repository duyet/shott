import XCTest

@MainActor
final class ArrowFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The Arrow tool draws an arrow with one drag. The panel restyles it, and when the panel closes the arrow keeps
    /// its bar next to it, where it can be bent, restyled and deleted. The tool bar marks Arrow as in use while the
    /// edit has an arrow (issue #27). Captured in light and in dark.
    func testDrawingAnArrowPickingAStyleAndBendingIt() throws {
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "-uitest", "-appearance", appearance]
            app.launch()
            let suffix = appearance == "dark" ? " dark" : ""

            let tool = app.buttons["tool.arrow"]
            XCTAssertTrue(tool.waitForExistence(timeout: 15), "The bar has an Arrow tool")
            XCTAssertNotEqual(tool.value as? String, "In use", "A new edit has no arrow")
            tool.tap()
            let done = app.buttons["panel.done"]
            XCTAssertTrue(done.waitForExistence(timeout: 5))
            let surface = app.descendants(matching: .any)["editor.arrowSurface"].firstMatch
            XCTAssertTrue(surface.waitForExistence(timeout: 5), "The Arrow tool offers the image to draw on")

            // From the gray "Send me a screenshot" bubble up to the blue "Yes, it's live now." one.
            drag(app, in: surface.frame, from: CGVector(dx: 0.2, dy: 0.42), to: CGVector(dx: 0.62, dy: 0.28))
            let arrow = app.descendants(matching: .any)["editor.arrow.0"].firstMatch
            XCTAssertTrue(arrow.waitForExistence(timeout: 10), "A drag should draw an arrow")
            XCTAssertTrue(app.buttons["editor.undo"].isEnabled, "The arrow is a step Undo can take back")
            attachScreenshot("1 Arrow panel\(suffix)", app)

            let outline = app.buttons["arrow.style.outline"]
            XCTAssertTrue(outline.waitForExistence(timeout: 5))
            outline.tap()
            XCTAssertTrue(outline.isSelected, "A tap on a style picks it for the drawn arrow")
            app.buttons["arrow.tint.blue"].tap()
            attachScreenshot("Arrow outline\(suffix)", app)

            // The picked arrow becomes two-headed, and so does the next one drawn: the last choice is remembered.
            app.buttons["arrow.style.double"].tap()
            drag(app, in: surface.frame, from: CGVector(dx: 0.8, dy: 0.72), to: CGVector(dx: 0.35, dy: 0.6))
            let second = app.descendants(matching: .any)["editor.arrow.1"].firstMatch
            XCTAssertTrue(second.waitForExistence(timeout: 10), "A second drag draws a second arrow")
            app.buttons["arrow.style.bold"].tap()
            app.buttons["arrow.tint.coral"].tap()

            done.tap()
            let delete = app.buttons["arrow.delete"]
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "The picked arrow keeps a bar next to it")
            XCTAssertTrue(app.buttons["export.copy"].waitForExistence(timeout: 5))
            XCTAssertEqual(tool.value as? String, "In use", "The bar marks the tool the edit uses")

            // The middle handle sits on the middle of a straight arrow. A drag on it bends the arrow.
            let middle = second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            middle.press(forDuration: 0.2, thenDragTo: middle.withOffset(CGVector(dx: 10, dy: 70)))
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "The bar comes back after the bend")
            attachScreenshot("2 Arrow drawn\(suffix)", app)

            delete.tap()
            XCTAssertTrue(second.waitForNonExistence(timeout: 5), "Delete removes the picked arrow")
            XCTAssertTrue(arrow.exists, "The other arrow stays")
            app.terminate()
        }
    }

    /// Add an arrow twice: the second must not land exactly on the first, or only one arrow would show.
    func testAddingTwoArrowsShowsTwo() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        let tool = app.buttons["tool.arrow"]
        XCTAssertTrue(tool.waitForExistence(timeout: 15))
        tool.tap()
        let add = app.buttons["arrow.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        XCTAssertTrue(app.descendants(matching: .any)["editor.arrow.0"].firstMatch.waitForExistence(timeout: 10))
        add.tap()
        XCTAssertTrue(app.descendants(matching: .any)["editor.arrow.1"].firstMatch.waitForExistence(timeout: 10))
        attachScreenshot("Arrow added twice", app)
        app.terminate()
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

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
