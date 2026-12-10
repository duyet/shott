import XCTest

@MainActor
final class ArrowFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The Arrow tool draws an arrow with one drag. Its tray restyles it. A tap on the tool puts it away and lets go
    /// of the arrow, and a tap on the arrow picks it again, with its options in the tray, where it can be bent,
    /// restyled and deleted. The dock marks Arrow as in use while the edit has an arrow (issue #27). Captured in
    /// light and in dark.
    func testDrawingAnArrowPickingAStyleAndBendingIt() throws {
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "-uitest", "-appearance", appearance]
            app.launch()
            let suffix = appearance == "dark" ? " dark" : ""

            let tool = app.buttons["tool.arrow"]
            XCTAssertTrue(tool.waitForExistence(timeout: 15), "The bar has an Arrow tool")
            XCTAssertNotEqual(tool.value as? String, "In use", "A new edit has no arrow")
            XCTAssertTrue(app.openTool("arrow"), "A tap on the tool opens it")
            let surface = app.descendants(matching: .any)["editor.arrowSurface"].firstMatch
            XCTAssertTrue(surface.waitForExistence(timeout: 5), "The Arrow tool offers the image to draw on")
            // gif-* frames become the website's animations (scripts/appstore_screens.py). Light only.
            if suffix.isEmpty { attachScreenshot("gif-arrow-01", app) }

            // From the gray "Send me a screenshot" bubble up to the blue "Yes, it's live now." one. Both ends are in
            // the upper half, clear of the dock.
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
            drag(app, in: surface.frame, from: CGVector(dx: 0.85, dy: 0.55), to: CGVector(dx: 0.35, dy: 0.5))
            let second = app.descendants(matching: .any)["editor.arrow.1"].firstMatch
            XCTAssertTrue(second.waitForExistence(timeout: 10), "A second drag draws a second arrow")
            if suffix.isEmpty { attachScreenshot("gif-arrow-04", app) }
            app.buttons["arrow.style.bold"].tap()
            app.buttons["arrow.tint.coral"].tap()

            XCTAssertTrue(app.closeTool("arrow"), "A tap on the open tool puts it away")
            let delete = app.buttons["arrow.delete"]
            XCTAssertTrue(delete.waitForNonExistence(timeout: 5), "Closing the tool lets go of the arrow")
            XCTAssertTrue(app.buttons["export.copy"].waitForExistence(timeout: 5))
            XCTAssertEqual(tool.value as? String, "In use", "The dock marks the tool the edit uses")
            XCTAssertFalse(app.buttons["tool.draw"].readsAsInUse, "An arrow is not a Draw line")
            // The dock with the in-use dot under Arrow.
            if suffix.isEmpty { attachScreenshot("Toolbar-in-use", app) }

            // With no tool open a tap on an arrow picks it, and its options fill the tray. The middle handle sits on
            // the middle of a straight arrow. A drag on it bends the arrow.
            second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "A tap on the arrow picks it, and the tray shows Delete")
            let middle = second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            middle.press(forDuration: 0.2, thenDragTo: middle.withOffset(CGVector(dx: 10, dy: 50)))
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "The arrow stays picked after the bend")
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
        XCTAssertTrue(app.openTool("arrow"))
        let add = app.buttons["arrow.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        XCTAssertTrue(app.descendants(matching: .any)["editor.arrow.0"].firstMatch.waitForExistence(timeout: 10))
        // The new arrow is picked, so the tray shows its Delete where Add was. A tap on bare picture lets go of it
        // and Add comes back.
        XCTAssertTrue(app.buttons["arrow.delete"].waitForExistence(timeout: 5), "The added arrow is picked")
        let surface = app.descendants(matching: .any)["editor.arrowSurface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5))
        let corner = surface.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: corner.minX + corner.width * 0.9, dy: corner.minY + corner.height * 0.08)).tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5), "A tap on bare picture lets go of the arrow")
        add.tap()
        XCTAssertTrue(app.descendants(matching: .any)["editor.arrow.1"].firstMatch.waitForExistence(timeout: 10))
        attachScreenshot("Arrow added twice", app)
        app.terminate()
    }

    /// Draw has no arrow controls. A tap on an arrow while Draw is open opens the Arrow tool on it, in the same tray,
    /// with the arrow picked.
    func testATapOnAnArrowInDrawOpensTheArrowTool() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        let arrowTool = app.buttons["tool.arrow"]
        XCTAssertTrue(arrowTool.waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("arrow"))
        let surface = app.descendants(matching: .any)["editor.arrowSurface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5))
        drag(app, in: surface.frame, from: CGVector(dx: 0.2, dy: 0.4), to: CGVector(dx: 0.8, dy: 0.4))
        XCTAssertTrue(app.descendants(matching: .any)["editor.arrow.0"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.closeTool("arrow"))

        XCTAssertTrue(app.openTool("draw"))
        let drawSurface = app.descendants(matching: .any)["editor.drawSurface"].firstMatch
        XCTAssertTrue(drawSurface.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["arrow.more"].exists, "Draw has no arrow controls")
        // Both surfaces cover the same picture, so the arrow's middle is at the same fraction of each.
        let frame = drawSurface.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.minX + frame.width * 0.5, dy: frame.minY + frame.height * 0.4))
            .tap()
        XCTAssertTrue(app.buttons["arrow.more"].waitForExistence(timeout: 5), "The tap opens the Arrow tool")
        XCTAssertTrue(app.buttons["arrow.delete"].exists, "The tapped arrow is picked")
        XCTAssertTrue(app.buttons["tool.arrow"].isSelected, "The Arrow tool is open")
        attachScreenshot("Arrow opened from Draw", app)
    }

    /// Bug: opening the Arrow or the Hide tool dropped the backdrop from the canvas, so drawing an arrow lost it. The
    /// canvas has the shape of the output, which includes the backdrop, with a tool open and after it is put away.
    func testTheBackdropStaysWhileTheArrowAndHideToolsAreOpen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.backdrop"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("backdrop"))
        XCTAssertTrue(app.closeTool("backdrop"))
        let shapeWithBackdrop = try outputShape(app)
        XCTAssertGreaterThan(shapeWithBackdrop, 0.47, "The output is wider than the bare screenshot: it has a backdrop")

        XCTAssertTrue(app.openTool("arrow"))
        let surface = app.descendants(matching: .any)["editor.arrowSurface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5))
        let arrowToolShape = settledShape(of: surface, at: shapeWithBackdrop)
        XCTAssertEqual(arrowToolShape, shapeWithBackdrop, accuracy: 0.01, "The Arrow tool dropped the backdrop")
        drag(app, in: surface.frame, from: CGVector(dx: 0.3, dy: 0.45), to: CGVector(dx: 0.7, dy: 0.35))
        XCTAssertTrue(app.descendants(matching: .any)["editor.arrow.0"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(shape(of: surface), shapeWithBackdrop, accuracy: 0.01, "Drawing an arrow dropped the backdrop")
        attachScreenshot("Arrow drawn over the backdrop", app)
        XCTAssertTrue(app.closeTool("arrow"))
        let canvas = app.descendants(matching: .any)["editor.canvas"].firstMatch
        let closedShape = settledShape(of: canvas, at: shapeWithBackdrop)
        XCTAssertEqual(
            closedShape, shapeWithBackdrop, accuracy: 0.01, "Putting the Arrow tool away dropped the backdrop")
        attachScreenshot("Arrow tool closed over the backdrop", app)

        XCTAssertTrue(app.openTool("redact"))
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

    /// The canvas used to resize while a panel opened or closed, so a shape read at once could be mid-resize (CI read
    /// 0.447, narrower than even the bare shot). The dock now lies over the canvas and never resizes it, but the
    /// picture still changes with the backdrop, so the wait stays. Waits up to 5 seconds for the shape to reach
    /// `expected`, and returns the last one read: a canvas that really lost its backdrop settles on the bare shot's shape and still fails.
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
