import XCTest

@MainActor
final class TextFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The Text tool adds a note with one tap and types it from a field above the keyboard, which never covers the
    /// field. Done shows the note with its bar, where the styles, fonts and colors restyle it. The tool bar marks Text
    /// as in use, and Copy exports it. Captured in light and in dark.
    func testAddingTypingAndStylingANote() throws {
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "-uitest", "-appearance", appearance]
            app.launch()
            let suffix = appearance == "dark" ? " dark" : ""

            let tool = app.buttons["tool.text"]
            XCTAssertTrue(tool.waitForExistence(timeout: 15), "The bar has a Text tool")
            XCTAssertNotEqual(tool.value as? String, "In use", "A new edit has no text")
            tool.tap()
            let surface = app.descendants(matching: .any)["editor.textSurface"].firstMatch
            XCTAssertTrue(surface.waitForExistence(timeout: 5), "The Text tool offers the image to tap")
            attachScreenshot("1 Label panel\(suffix)", app)
            // gif-* frames become the website's animations (scripts/appstore_screens.py). Light only.
            if suffix.isEmpty { attachScreenshot("gif-label-01", app) }

            surface.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
            let field = app.descendants(matching: .any)["note.field"].firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 5), "A tap on the image starts typing")
            field.tap()
            field.typeText("Look here")
            let note = app.descendants(matching: .any)["editor.note.0"].firstMatch
            XCTAssertTrue(note.waitForExistence(timeout: 5), "The note is on the picture while it is typed")
            let keyboard = app.keyboards.firstMatch
            if keyboard.exists {
                XCTAssertLessThanOrEqual(
                    field.frame.maxY, keyboard.frame.minY + 1, "The keyboard does not cover the field")
            } else {
                print("ui-note no software keyboard showed, so the field's place over it is unchecked")
            }
            attachScreenshot("Label typing\(suffix)", app)
            if suffix.isEmpty { attachScreenshot("gif-label-02", app) }

            app.buttons["note.doneTyping"].tap()
            let delete = app.buttons["note.delete"]
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "Done shows the note with its bar")
            XCTAssertTrue(note.label.contains("Look here"), "The note has the typed words: \(note.label)")
            XCTAssertTrue(app.buttons["editor.undo"].isEnabled, "The note is a step Undo can take back")
            XCTAssertEqual(tool.value as? String, "In use", "The bar marks the tool the edit uses")
            attachScreenshot("2 Label added\(suffix)", app)
            if suffix.isEmpty { attachScreenshot("gif-label-03", app) }

            for (index, style) in ["plain", "outline", "highlight"].enumerated() {
                let button = app.buttons["note.style.\(style)"]
                XCTAssertTrue(button.waitForExistence(timeout: 5), style)
                button.tap()
                XCTAssertTrue(button.isSelected, "A tap on a style picks it for the note")
                attachScreenshot("Label style \(style)\(suffix)", app)
                if suffix.isEmpty { attachScreenshot("gif-label-0\(index + 4)", app) }
            }
            app.buttons["note.style.label"].tap()
            app.buttons["note.font.serif"].tap()
            XCTAssertTrue(app.buttons["note.font.serif"].isSelected, "A tap on a font picks it")
            app.buttons["note.tint.blue"].tap()
            attachScreenshot("Label serif blue\(suffix)", app)

            // Edit types in the note again. The words carry on from where they were.
            app.buttons["note.edit"].tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5), "Edit opens the field again")
            field.tap()
            field.typeText(" now")
            app.buttons["note.doneTyping"].tap()
            XCTAssertTrue(delete.waitForExistence(timeout: 5))
            XCTAssertTrue(note.label.contains("Look here now"), "The words were added to: \(note.label)")

            let copy = app.buttons["export.copy"]
            XCTAssertTrue(copy.waitForExistence(timeout: 5))
            copy.tap()
            XCTAssertTrue(app.buttons["recent.0"].waitForExistence(timeout: 15), "Copy keeps the edit in Recent")
            app.terminate()
        }
    }

    /// A tap that adds a note and Done with no words leaves nothing: no note, and nothing for Undo.
    func testANoteLeftEmptyLeavesNothing() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        let tool = app.buttons["tool.text"]
        XCTAssertTrue(tool.waitForExistence(timeout: 15))
        tool.tap()
        let add = app.buttons["note.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let field = app.descendants(matching: .any)["note.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Add text starts typing")
        app.buttons["note.doneTyping"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["editor.note.0"].firstMatch.exists, "No empty note is left")
        XCTAssertFalse(app.buttons["editor.undo"].isEnabled, "An empty note leaves no step")
    }

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
