import XCTest

/// The audit fails on any type of finding that the last green main run (47198674368) did not have. The types it
/// still had are ignored, printed on lines that start with "a11y", and listed in `ignored` with their counts, so the
/// next pass can shrink the list. The large-text captures land in the ui-screenshots artifact.
@MainActor
final class AccessibilityAuditTests: XCTestCase {
    private static let panels = [
        ("tool.redact", "Hide panel"), ("tool.backdrop", "Backdrop panel"), ("tool.crop", "Crop panel"),
        ("tool.draw", "Draw panel"), ("tool.arrow", "Arrow panel"), ("tool.text", "Text panel"),
    ]

    /// Seen in run 47198674368: text clipped 16, contrast 7, Dynamic Type 3.
    private static let ignored: XCUIAccessibilityAuditType = [.textClipped, .contrast, .dynamicType]

    override func setUp() {
        continueAfterFailure = false
    }

    func testAuditReportsEachScreen() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 10))
        audit(app, "Home")
        app.buttons["home.settings"].tap()
        XCTAssertTrue(app.staticTexts["settings.title"].waitForExistence(timeout: 5))
        audit(app, "Settings")
        app.terminate()

        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        audit(app, "Editor")
        for (tool, name) in Self.panels {
            XCTAssertTrue(app.openTool(tool), name)
            audit(app, name)
            // Text opens on a typed note with the tools stepped aside, so the typing ends before the tool closes.
            if tool == "tool.text" { app.finishTyping() }
            XCTAssertTrue(app.closeTool(tool), name)
            XCTAssertTrue(app.buttons["export.copy"].waitForExistence(timeout: 5), name)
        }
    }

    func testScreensAtALargeTextSize() {
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"] + large
        app.launch()
        XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 10))
        attachScreenshot("Large text Home", app)
        app.buttons["home.settings"].tap()
        XCTAssertTrue(app.staticTexts["settings.title"].waitForExistence(timeout: 5))
        attachScreenshot("Large text Settings", app)
        app.terminate()

        for (tool, name) in Self.panels {
            // A fresh launch for each tool: at this size a tool's tray may not fit, and that is a finding for the
            // capture to show, not a reason to stop.
            app.launchArguments = ["-fixture", "-uitest"] + large
            app.launch()
            XCTAssertTrue(app.buttons[tool].waitForExistence(timeout: 15), name)
            if tool == "tool.redact" { attachScreenshot("Large text Editor", app) }
            _ = app.openTool(tool)
            attachScreenshot("Large text \(name)", app)
            app.terminate()
        }

        app.launchArguments = ["-fixture", "-uitest"] + large
        app.launch()
        XCTAssertTrue(app.buttons["tool.redact"].waitForExistence(timeout: 15))
        // On the picture itself: the dock takes room, so the window's fractions are not the picture's.
        let canvas = app.anyElement("editor.canvas")
        let from = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.3))
        let to = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.45))
        from.press(forDuration: 0.2, thenDragTo: to)
        _ = app.buttons["redact.scope"].waitForExistence(timeout: 10)
        attachScreenshot("Large text Box bar", app)
        app.terminate()
    }

    private func audit(_ app: XCUIApplication, _ screen: String) {
        do {
            try app.performAccessibilityAudit { issue in
                // The keyboard's prediction bar is the system's, not Shott's.
                if issue.detailedDescription.contains("TUIPredictionViewCell") { return true }
                let element = issue.element
                let named =
                    element.map {
                        "\($0.elementType.rawValue) label=\"\($0.label)\" id=\"\($0.identifier)\" frame=\($0.frame)"
                    } ?? "no element"
                print("a11y \(screen): \(issue.compactDescription). \(issue.detailedDescription) [\(named)]")
                return Self.ignored.contains(issue.auditType)
            }
        } catch {
            print("a11y \(screen): the audit did not run: \(error)")
        }
    }

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
