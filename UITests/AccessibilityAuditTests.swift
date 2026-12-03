import XCTest

/// Evidence for the accessibility review, not a gate. The audit's findings go to the test log on lines that start
/// with "a11y", and CI prints them. The large-text captures land in the ui-screenshots artifact.
@MainActor
final class AccessibilityAuditTests: XCTestCase {
    private static let panels = [
        ("tool.redact", "Hide panel"), ("tool.backdrop", "Backdrop panel"), ("tool.crop", "Crop panel"),
        ("tool.text", "Text panel"),
    ]

    override func setUp() {
        continueAfterFailure = false
    }

    /// Runs Xcode's accessibility audit on each screen and reports what it finds. A finding never fails the run.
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
            app.buttons[tool].tap()
            let done = app.buttons["panel.done"]
            XCTAssertTrue(done.waitForExistence(timeout: 5), name)
            audit(app, name)
            done.tap()
            XCTAssertTrue(app.buttons["export.copy"].waitForExistence(timeout: 5), name)
        }
    }

    /// The main screens at the first accessibility text size.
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
            // A fresh launch for each panel: at this size a Done button may not be reachable, and that is a finding
            // for the capture to show, not a reason to stop.
            app.launchArguments = ["-fixture", "-uitest"] + large
            app.launch()
            XCTAssertTrue(app.buttons[tool].waitForExistence(timeout: 15), name)
            if tool == "tool.redact" { attachScreenshot("Large text Editor", app) }
            app.buttons[tool].tap()
            _ = app.buttons["panel.done"].waitForExistence(timeout: 5)
            attachScreenshot("Large text \(name)", app)
            app.terminate()
        }
    }

    private func audit(_ app: XCUIApplication, _ screen: String) {
        do {
            try app.performAccessibilityAudit { issue in
                // The element names what to fix: its type, label, identifier and frame.
                let element = issue.element
                let named =
                    element.map {
                        "\($0.elementType.rawValue) label=\"\($0.label)\" id=\"\($0.identifier)\" frame=\($0.frame)"
                    } ?? "no element"
                print("a11y \(screen): \(issue.compactDescription). \(issue.detailedDescription) [\(named)]")
                return true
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
