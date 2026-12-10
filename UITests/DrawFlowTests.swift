import XCTest

@MainActor
final class DrawFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The Draw tool opens on the pen. A drag draws a line and a tap on Marker switches to the highlighter; each line
    /// is one step for Undo. The eraser takes away the line it crosses and leaves the rest. With the panel closed a
    /// tap on a line picks it, and the tray offers Delete for it, and Copy exports the drawing. Captured in light and
    /// in dark. Every drag starts and ends in the upper part of the picture, clear of the dock.
    func testDrawingWithThePenAndTheMarkerThenErasing() throws {
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "-uitest", "-appearance", appearance]
            app.launch()
            let suffix = appearance == "dark" ? " dark" : ""

            let tool = app.buttons["tool.draw"]
            XCTAssertTrue(tool.waitForExistence(timeout: 15), "The bar has a Draw tool")
            XCTAssertFalse(tool.readsAsInUse, "A new edit has no drawing")
            XCTAssertTrue(app.openTool("draw"), "A tap on the tool opens it")
            let surface = app.descendants(matching: .any)["editor.drawSurface"].firstMatch
            XCTAssertTrue(surface.waitForExistence(timeout: 5), "The Draw tool offers the image to draw on")
            for mode in ["pen", "marker", "eraser"] {
                XCTAssertTrue(app.buttons["draw.mode.\(mode)"].exists, "The palette has the \(mode)")
            }
            XCTAssertFalse(app.buttons["draw.mode.arrow"].exists, "Arrows have their own tool")
            XCTAssertTrue(app.buttons["draw.mode.pen"].isSelected, "Draw opens on the pen")
            // The width is behind the tray's More, which swaps the nibs for it.
            app.expandOptions("draw.more")
            XCTAssertTrue(app.sliders["stroke.width"].waitForExistence(timeout: 5), "The pen has a width")
            app.collapseOptions("draw.more")
            XCTAssertTrue(app.buttons["draw.mode.pen"].waitForExistence(timeout: 5), "The nibs come back")
            attachScreenshot("Draw-palette\(suffix)", app)
            // gif-* frames become the website's animations (scripts/appstore_screens.py). Light only.
            if suffix.isEmpty { attachScreenshot("gif-draw-01", app) }

            // An underline, then a check mark in two strokes.
            drag(app, in: surface.frame, from: CGVector(dx: 0.1, dy: 0.42), to: CGVector(dx: 0.6, dy: 0.42))
            XCTAssertTrue(stroke(app, 0).waitForExistence(timeout: 10), "A drag draws a line")
            XCTAssertTrue(app.buttons["editor.undo"].isEnabled, "The line is a step Undo can take back")
            app.buttons["stroke.tint.blue"].tap()
            drag(app, in: surface.frame, from: CGVector(dx: 0.66, dy: 0.5), to: CGVector(dx: 0.72, dy: 0.56))
            drag(app, in: surface.frame, from: CGVector(dx: 0.72, dy: 0.56), to: CGVector(dx: 0.88, dy: 0.38))
            XCTAssertTrue(stroke(app, 2).waitForExistence(timeout: 10), "Each drag is its own line")
            attachScreenshot("Draw-pen\(suffix)", app)
            if suffix.isEmpty { attachScreenshot("gif-draw-02", app) }

            let marker = app.buttons["draw.mode.marker"]
            marker.tap()
            XCTAssertTrue(marker.isSelected, "A tap on a nib picks it")
            drag(app, in: surface.frame, from: CGVector(dx: 0.08, dy: 0.25), to: CGVector(dx: 0.62, dy: 0.25))
            XCTAssertTrue(stroke(app, 3).waitForExistence(timeout: 10), "The marker draws a line")
            attachScreenshot("Draw-marker\(suffix)", app)
            if suffix.isEmpty { attachScreenshot("gif-draw-03", app) }

            // The eraser crosses the underline only.
            app.buttons["draw.mode.eraser"].tap()
            drag(app, in: surface.frame, from: CGVector(dx: 0.3, dy: 0.34), to: CGVector(dx: 0.3, dy: 0.5))
            XCTAssertTrue(stroke(app, 3).waitForNonExistence(timeout: 10), "The eraser takes away the line it crosses")
            XCTAssertEqual(strokes(app).count, 3, "The other lines stay")
            attachScreenshot("Draw erased\(suffix)", app)
            if suffix.isEmpty { attachScreenshot("gif-draw-04", app) }

            XCTAssertTrue(app.closeTool("draw"), "A tap on the open tool puts it away")
            XCTAssertEqual(tool.value as? String, "In use", "The dock marks the tool the edit uses")
            // The first line left is the short stroke of the check mark. A tap on it picks it, and its options fill
            // the tray.
            stroke(app, 0).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let delete = app.buttons["stroke.delete"]
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "The picked line shows Delete in the tray")
            attachScreenshot("Draw picked\(suffix)", app)
            delete.tap()
            XCTAssertTrue(stroke(app, 2).waitForNonExistence(timeout: 5), "Delete removes the picked line")
            XCTAssertEqual(strokes(app).count, 2)

            let copy = app.buttons["export.copy"]
            XCTAssertTrue(copy.waitForExistence(timeout: 5))
            copy.tap()
            XCTAssertTrue(app.buttons["recent.0"].waitForExistence(timeout: 15), "Copy keeps the edit in Recent")
            app.terminate()
        }
    }

    /// A highlight sits on words, so a hold on a highlighted word still opens the menu, and its Copy words copies the
    /// word, as on bare image.
    func testAHoldOnAHighlightedWordStillCopiesIt() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(app.buttons["tool.draw"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("draw"))
        let marker = app.buttons["draw.mode.marker"]
        XCTAssertTrue(marker.waitForExistence(timeout: 5))
        marker.tap()
        let surface = app.descendants(matching: .any)["editor.drawSurface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5))
        // Over the second bubble, "Yes, it's live now.", about y 24% and x 53-95% of the image.
        drag(app, in: surface.frame, from: CGVector(dx: 0.55, dy: 0.24), to: CGVector(dx: 0.93, dy: 0.24))
        XCTAssertTrue(stroke(app, 0).waitForExistence(timeout: 10))
        XCTAssertTrue(app.closeTool("draw"))

        let canvas = app.descendants(matching: .any)["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.holdAndCopyWords(at: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.24))),
            "The menu offers Copy words on a highlighted word")
        let result = app.descendants(matching: .any)["text.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 40), "Copy words on a highlighted word copies it")
        let recognized = try XCTUnwrap(result.value as? String).lowercased()
        XCTAssertTrue(recognized.contains("live now"), "The highlighted bubble is read: \(recognized)")
        attachScreenshot("Draw hold copies", app)
    }

    /// With a backdrop, a drag on the backdrop beside the screenshot draws a line there: marks are not held to the
    /// screenshot.
    func testDrawingALineOnTheBackdrop() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()

        XCTAssertTrue(app.buttons["tool.backdrop"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("backdrop"))
        let gradient = app.buttons["gradient.2"]
        XCTAssertTrue(gradient.waitForExistence(timeout: 5))
        gradient.tap()
        XCTAssertTrue(app.closeTool("backdrop"))

        XCTAssertTrue(app.openTool("draw"))
        let surface = app.descendants(matching: .any)["editor.drawSurface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5), "The Draw tool offers the whole render to draw on")
        // The surface is the whole render. Its top few percent are the backdrop's padding above the screenshot.
        drag(app, in: surface.frame, from: CGVector(dx: 0.15, dy: 0.025), to: CGVector(dx: 0.85, dy: 0.03))
        XCTAssertTrue(stroke(app, 0).waitForExistence(timeout: 10), "A drag on the backdrop draws a line")
        attachScreenshot("Draw-on-backdrop", app)

        XCTAssertTrue(app.closeTool("draw"))
        stroke(app, 0).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.buttons["stroke.delete"].waitForExistence(timeout: 5),
            "A line on the backdrop is picked like any other")
    }

    private func stroke(_ app: XCUIApplication, _ index: Int) -> XCUIElement {
        app.descendants(matching: .any)["editor.stroke.\(index)"].firstMatch
    }

    private func strokes(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "editor.stroke."))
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
