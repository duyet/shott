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
            // gif-* frames become the website's animations (scripts/appstore_screens.py). Light only.
            if suffix.isEmpty { attachScreenshot("gif-arrow-01", app) }

            // From the gray "Send me a screenshot" bubble up to the blue "Yes, it's live now." one.
            drag(app, in: surface.frame, from: CGVector(dx: 0.2, dy: 0.42), to: CGVector(dx: 0.62, dy: 0.28))
            let arrow = app.descendants(matching: .any)["editor.arrow.0"].firstMatch
            XCTAssertTrue(arrow.waitForExistence(timeout: 10), "A drag should draw an arrow")
            XCTAssertTrue(app.buttons["editor.undo"].isEnabled, "The arrow is a step Undo can take back")
            attachScreenshot("1 Arrow panel\(suffix)", app)
            if suffix.isEmpty {
                attachScreenshot("gif-arrow-02", app)
                // The Arrow panel of the redesign (docs/design/editor-redesign.md), with the arrow it drew.
                attachScreenshot("Arrow-panel-new", app)
            }

            let outline = app.buttons["arrow.style.outline"]
            XCTAssertTrue(outline.waitForExistence(timeout: 5))
            outline.tap()
            XCTAssertTrue(outline.isSelected, "A tap on a style picks it for the drawn arrow")
            app.buttons["arrow.tint.blue"].tap()
            attachScreenshot("Arrow outline\(suffix)", app)
            if suffix.isEmpty { attachScreenshot("gif-arrow-03", app) }

            // The picked arrow becomes two-headed, and so does the next one drawn: the last choice is remembered.
            app.buttons["arrow.style.double"].tap()
            drag(app, in: surface.frame, from: CGVector(dx: 0.8, dy: 0.72), to: CGVector(dx: 0.35, dy: 0.6))
            let second = app.descendants(matching: .any)["editor.arrow.1"].firstMatch
            XCTAssertTrue(second.waitForExistence(timeout: 10), "A second drag draws a second arrow")
            if suffix.isEmpty { attachScreenshot("gif-arrow-04", app) }
            app.buttons["arrow.style.bold"].tap()
            app.buttons["arrow.tint.coral"].tap()

            done.tap()
            let delete = app.buttons["arrow.delete"]
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "The picked arrow keeps a bar next to it")
            XCTAssertTrue(app.buttons["export.copy"].waitForExistence(timeout: 5))
            XCTAssertEqual(tool.value as? String, "In use", "The bar marks the tool the edit uses")
            XCTAssertNotEqual(app.buttons["tool.draw"].value as? String, "In use", "An arrow is not a Draw line")
            // The bar with the in-use dot under Arrow.
            if suffix.isEmpty { attachScreenshot("Toolbar-in-use", app) }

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

    /// Draw has no arrow controls. A tap on an arrow while Draw is open opens the Arrow tool on it, in the same sheet,
    /// with the arrow picked.
    func testATapOnAnArrowInDrawOpensTheArrowTool() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        let arrowTool = app.buttons["tool.arrow"]
        XCTAssertTrue(arrowTool.waitForExistence(timeout: 15))
        arrowTool.tap()
        let surface = app.descendants(matching: .any)["editor.arrowSurface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5))
        drag(app, in: surface.frame, from: CGVector(dx: 0.2, dy: 0.5), to: CGVector(dx: 0.8, dy: 0.5))
        XCTAssertTrue(app.descendants(matching: .any)["editor.arrow.0"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["panel.done"].tap()

        app.buttons["tool.draw"].tap()
        let drawSurface = app.descendants(matching: .any)["editor.drawSurface"].firstMatch
        XCTAssertTrue(drawSurface.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["arrow.add"].exists, "Draw has no arrow controls")
        // Both surfaces cover the same picture, so the arrow's middle is at the same fraction of each.
        let frame = drawSurface.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.minX + frame.width * 0.5, dy: frame.minY + frame.height * 0.5))
            .tap()
        XCTAssertTrue(app.buttons["arrow.add"].waitForExistence(timeout: 5), "The tap opens the Arrow tool")
        XCTAssertTrue(app.buttons["arrow.delete"].exists, "The tapped arrow is picked")
        XCTAssertTrue(app.buttons["panel.done"].exists, "The tool stays open")
        attachScreenshot("Arrow opened from Draw", app)
    }

    /// Bug: opening the Arrow or the Hide tool dropped the backdrop from the canvas, so drawing an arrow lost it. The
    /// canvas has the shape of the output, which includes the backdrop, with a tool's panel open and after Done.
    func testTheBackdropStaysWhileTheArrowAndHideToolsAreOpen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        let backdrop = app.buttons["tool.backdrop"]
        XCTAssertTrue(backdrop.waitForExistence(timeout: 15))
        backdrop.tap()
        let done = app.buttons["panel.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        let shapeWithBackdrop = try outputShape(app)
        XCTAssertGreaterThan(shapeWithBackdrop, 0.47, "The output is wider than the bare screenshot: it has a backdrop")

        app.buttons["tool.arrow"].tap()
        let surface = app.descendants(matching: .any)["editor.arrowSurface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5))
        let arrowToolShape = settledShape(of: surface, at: shapeWithBackdrop)
        XCTAssertEqual(arrowToolShape, shapeWithBackdrop, accuracy: 0.01, "The Arrow tool dropped the backdrop")
        drag(app, in: surface.frame, from: CGVector(dx: 0.3, dy: 0.45), to: CGVector(dx: 0.7, dy: 0.35))
        XCTAssertTrue(app.descendants(matching: .any)["editor.arrow.0"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(shape(of: surface), shapeWithBackdrop, accuracy: 0.01, "Drawing an arrow dropped the backdrop")
        attachScreenshot("Arrow drawn over the backdrop", app)
        done.tap()
        let canvas = app.descendants(matching: .any)["editor.canvas"].firstMatch
        let closedShape = settledShape(of: canvas, at: shapeWithBackdrop)
        XCTAssertEqual(closedShape, shapeWithBackdrop, accuracy: 0.01, "Done dropped the backdrop")
        attachScreenshot("Arrow tool closed over the backdrop", app)

        app.buttons["tool.redact"].tap()
        let selection = app.descendants(matching: .any)["editor.selection"].firstMatch
        XCTAssertTrue(selection.waitForExistence(timeout: 5))
        let hideToolShape = settledShape(of: selection, at: shapeWithBackdrop)
        XCTAssertEqual(hideToolShape, shapeWithBackdrop, accuracy: 0.01, "The Hide tool dropped the backdrop")
        attachScreenshot("Hide tool over the backdrop", app)
    }

    /// Width over height of what the canvas shows. The size label is the output's, backdrop included.
    private func outputShape(_ app: XCUIApplication) throws -> CGFloat {
        let size = app.staticTexts["editor.size"]
        XCTAssertTrue(size.waitForExistence(timeout: 5))
        let numbers = size.label.replacingOccurrences(of: ",", with: "").split(separator: " ").compactMap { Double($0) }
        XCTAssertEqual(numbers.count, 2, "No size in \(size.label)")
        return CGFloat(numbers[0] / numbers[1])
    }

    /// The canvas resizes while a panel opens or closes, so a shape read at once can be mid-resize (CI read 0.447,
    /// narrower than even the bare shot). Waits up to 5 seconds for the shape to reach `expected`, and returns the last
    /// one read: a canvas that really lost its backdrop settles on the bare shot's shape and still fails.
    private func settledShape(of element: XCUIElement, at expected: CGFloat) -> CGFloat {
        let deadline = Date().addingTimeInterval(5)
        var current = shape(of: element)
        while abs(current - expected) > 0.01, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            current = shape(of: element)
        }
        return current
    }

    private func shape(of element: XCUIElement) -> CGFloat {
        element.frame.width / element.frame.height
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
