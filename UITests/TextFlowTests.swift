import XCTest

@MainActor
final class TextFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Opening the Text tool puts a placeholder note on the picture and starts typing in it at once: the keyboard is
    /// up, the placeholder is selected, so typing replaces it, and the picture keeps the note above the keyboard. The
    /// tools step aside while the words are typed, and Done typing in the tray ends it, with the note still picked and
    /// its options in the tray, where the styles, fonts and colors restyle it. The dock marks Text as in use, and Copy
    /// exports it. Captured in light and in dark.
    func testAddingEditingAndStylingANote() throws {
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "-uitest", "-appearance", appearance]
            app.launch()
            let suffix = appearance == "dark" ? " dark" : ""

            let tool = app.buttons["tool.text"]
            XCTAssertTrue(tool.waitForExistence(timeout: 15), "The dock has a Text tool")
            XCTAssertFalse(tool.readsAsInUse, "A new edit has no text")
            XCTAssertTrue(app.openTool("text"), "Opening Text starts the typing at once")
            let note = app.descendants(matching: .any)["editor.note.0"].firstMatch
            XCTAssertTrue(note.waitForExistence(timeout: 5), "Opening Text puts a note on the picture")
            XCTAssertEqual(note.label, "Text 1 of 1: Text", "The note holds the placeholder")
            let field = app.descendants(matching: .any)["note.field"].firstMatch
            XCTAssertTrue(field.exists, "The note is typed on the canvas")
            let keyboard = app.keyboards.firstMatch
            _ = keyboard.waitForExistence(timeout: 5)
            XCTAssertTrue(tool.waitForNonExistence(timeout: 5), "The tools step aside while the words are typed")
            XCTAssertTrue(app.buttons["export.copy"].isHittable, "Copy stays in reach over the keyboard")
            XCTAssertTrue(app.buttons["editor.undo"].isEnabled, "The note is one step Undo can take back")
            attachScreenshot("1 Label panel\(suffix)", app)
            // gif-* frames become the website's animations (scripts/appstore_screens.py). Light only.
            if suffix.isEmpty { attachScreenshot("gif-label-01", app) }

            // The text view selects the placeholder a beat after it takes the focus, so the first letter replaces it.
            Thread.sleep(forTimeInterval: 0.8)
            field.typeText("Look here")
            XCTAssertEqual(note.label, "Text 1 of 1: Look here", "Typing replaced the placeholder: \(note.label)")
            XCTAssertTrue(
                field.frame.contains(CGPoint(x: note.frame.midX, y: note.frame.midY)),
                "The words are typed on the note itself: \(field.frame) \(note.frame)")
            if keyboard.exists {
                XCTAssertLessThanOrEqual(
                    field.frame.maxY, keyboard.frame.minY + 1, "The keyboard does not cover the note")
            } else {
                print("ui-note no software keyboard showed, so the note's place over it is unchecked")
            }
            attachScreenshot("Label typing\(suffix)", app)
            if suffix.isEmpty {
                attachScreenshot("gif-label-02", app)
                attachScreenshot("Text-typing-inline", app)
            }

            app.finishTyping()
            let delete = app.buttons["note.delete"]
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "Done typing leaves the note picked, with its options")
            XCTAssertTrue(note.label.contains("Look here"), "The note has the typed words: \(note.label)")
            XCTAssertTrue(tool.readsAsInUse, "The dock marks the tool the edit uses")
            attachScreenshot("2 Label added\(suffix)", app)
            if suffix.isEmpty { attachScreenshot("gif-label-03", app) }

            for (index, style) in ["plain", "outline", "highlight"].enumerated() {
                let button = app.buttons["note.style.\(style)"]
                XCTAssertTrue(button.waitForExistence(timeout: 5), style)
                button.tap()
                XCTAssertTrue(button.waitUntilSelected(), "A tap on a style picks it for the note")
                attachScreenshot("Label style \(style)\(suffix)", app)
                if suffix.isEmpty { attachScreenshot("gif-label-0\(index + 4)", app) }
            }
            app.buttons["note.style.label"].tap()
            // The fonts are behind the tray's More, the colors on its second row.
            app.expandOptions("note.more")
            app.buttons["note.font.serif"].tap()
            XCTAssertTrue(app.buttons["note.font.serif"].waitUntilSelected(), "A tap on a font picks it")
            app.collapseOptions("note.more")
            app.buttons["note.tint.blue"].tap()
            attachScreenshot("Label serif blue\(suffix)", app)

            // Edit types in the note again. The words carry on from where they were.
            app.buttons["note.edit"].tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5), "Edit types on the note again")
            _ = keyboard.waitForExistence(timeout: 5)
            // The text view puts the caret after the last word a beat after it takes the focus.
            Thread.sleep(forTimeInterval: 0.8)
            field.typeText(" now")
            app.finishTyping()
            XCTAssertTrue(delete.waitForExistence(timeout: 5))
            XCTAssertTrue(note.label.contains("Look here now"), "The words were added to: \(note.label)")

            let copy = app.buttons["export.copy"]
            XCTAssertTrue(copy.waitForExistence(timeout: 5))
            copy.tap()
            XCTAssertTrue(app.buttons["recent.0"].waitForExistence(timeout: 15), "Copy keeps the edit in Recent")
            app.terminate()
        }
    }

    /// A note nobody edits keeps the placeholder and Copy exports it.
    func testAPlaceholderNoteIsKept() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(app.buttons["tool.text"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("text"))
        let note = app.descendants(matching: .any)["editor.note.0"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.label, "Text 1 of 1: Text")
        // The typing ends with nothing typed.
        app.finishTyping()
        XCTAssertTrue(
            app.buttons["note.delete"].waitForExistence(timeout: 5), "The note stays picked, with its options")
        XCTAssertEqual(note.label, "Text 1 of 1: Text", "Ending the typing keeps the note as it is")
        XCTAssertTrue(app.closeTool("text"))
        XCTAssertEqual(note.label, "Text 1 of 1: Text", "Putting the tool away keeps the note as it is")
        let copy = app.buttons["export.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(app.buttons["recent.0"].waitForExistence(timeout: 15), "Copy keeps the edit in Recent")
    }

    /// Clearing all the words while editing deletes the note.
    func testClearingTheWordsDeletesTheNote() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(app.buttons["tool.text"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("text"))
        let note = app.descendants(matching: .any)["editor.note.0"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        // Opening Text already types in the note, with the placeholder selected.
        let field = app.descendants(matching: .any)["note.field"].firstMatch
        XCTAssertTrue(field.exists, "Opening Text starts the typing")
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        Thread.sleep(forTimeInterval: 0.8)
        field.typeText(XCUIKeyboardKey.delete.rawValue)
        app.buttons["note.doneTyping"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["editor.note.0"].firstMatch.exists, "No empty note is left")
    }

    /// The corner handle sizes a note freely: dragging it far from the note makes it as big as the picture allows, well
    /// past the size slider's top. The placeholder is dragged here so the store capture of a typed note stays small.
    func testAHandleDragSizesANoteBeyondTheSlider() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "-uitest"]
        app.launch()
        XCTAssertTrue(app.buttons["tool.text"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.openTool("text"))
        let note = app.descendants(matching: .any)["editor.note.0"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        // The handle is for the picked note, not while its words are typed, so the typing ends first.
        app.finishTyping()
        // The canvas pans back when the typing ends, so the note is measured once it stops moving.
        var before = note.frame
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.3)
            let now = note.frame
            if now == before { break }
            before = now
        }
        // The handle is on the note's bottom trailing corner.
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: before.maxX, dy: before.maxY))
            .press(
                forDuration: 0.1,
                thenDragTo: origin.withOffset(CGVector(dx: before.maxX + 140, dy: before.maxY + 80)))
        let expected = before.width * 2
        let deadline = Date().addingTimeInterval(5)
        while note.frame.width <= expected, Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertGreaterThan(note.frame.width, expected, "The handle made the note much bigger")
        attachScreenshot("Label-large", app)
    }

    private func attachScreenshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
