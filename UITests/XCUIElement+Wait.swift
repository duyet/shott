import XCTest

extension XCUIElement {
    /// A tap reaches the accessibility tree a moment later, so on a loaded runner a check made right after it can
    /// still read the old state. Waits until the element reads as selected.
    func waitUntilSelected(timeout: TimeInterval = 5) -> Bool {
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: self)
        return XCTWaiter.wait(for: [selected], timeout: timeout) == .completed
    }

    /// The same wait for the other way round: until the element no longer reads as selected.
    func waitUntilNotSelected(timeout: TimeInterval = 5) -> Bool {
        let notSelected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == false"), object: self)
        return XCTWaiter.wait(for: [notSelected], timeout: timeout) == .completed
    }

    /// A layout that is still settling can leave a control off screen for a moment. Waits until it can be tapped.
    func waitUntilHittable(timeout: TimeInterval = 5) -> Bool {
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: self)
        return XCTWaiter.wait(for: [hittable], timeout: timeout) == .completed
    }

    /// Whether a tool button says the edit uses the tool. Its value is "In use" while the tool is closed and
    /// "Open, in use" while it is open.
    var readsAsInUse: Bool { (value as? String ?? "").lowercased().contains("in use") }
}

/// The one-thumb editor has no Done: a tool opens with a tap on it and closes with a second tap. Its options are the
/// two rows of the dock's tray (`editor.tray`), with the less used ones behind the tray's own More.
extension XCUIApplication {
    /// Any element by its accessibility identifier, whatever its type.
    func anyElement(_ identifier: String) -> XCUIElement {
        descendants(matching: .any)[identifier].firstMatch
    }

    /// The dock's tray: the options of the open tool, the picked mark, More, or the tray at rest.
    var tray: XCUIElement { anyElement("editor.tray") }

    /// Taps a tool in the dock and waits until it opened. `name` is "redact" or "tool.redact". Text opens on a note
    /// with the keyboard up and hides the tools, so it waits for the note's field instead.
    @discardableResult
    func openTool(_ name: String, timeout: TimeInterval = 5) -> Bool {
        let identifier = name.hasPrefix("tool.") ? name : "tool.\(name)"
        let tool = anyElement(identifier)
        guard tool.waitForExistence(timeout: timeout) else { return false }
        tool.tap()
        if identifier == "tool.text" { return anyElement("note.field").waitForExistence(timeout: timeout) }
        return tool.waitUntilSelected(timeout: timeout)
    }

    /// A tap on the open tool puts it away, and lets go of what is picked. Waits until it no longer reads as open.
    /// Not for Text while its words are typed: the tools are hidden then, so end the typing first (`finishTyping`).
    @discardableResult
    func closeTool(_ name: String, timeout: TimeInterval = 5) -> Bool {
        let identifier = name.hasPrefix("tool.") ? name : "tool.\(name)"
        let tool = anyElement(identifier)
        guard tool.waitForExistence(timeout: timeout) else { return false }
        tool.tap()
        return tool.waitUntilNotSelected(timeout: timeout)
    }

    /// Ends the typing in a note. The note stays picked and the tools come back.
    func finishTyping(timeout: TimeInterval = 5) {
        let done = buttons["note.doneTyping"]
        XCTAssertTrue(done.waitForExistence(timeout: timeout), "A note is being typed")
        done.tap()
        XCTAssertTrue(buttons["tool.text"].waitForExistence(timeout: timeout), "The tools come back after the typing")
    }

    /// A tap on the page around the picture, 12 points left of the picture's left edge, level with its middle. The
    /// picture keeps a 24 point margin inside the canvas, so this is bare page at every size, the notch of a phone on
    /// its side included, and in the share extension's sheet. With no tool open it lets go of what is picked, else it
    /// shows the dock or folds it away (`EditorModel.tapMargin`).
    func tapMargin() {
        let frame = anyElement("editor.canvas").frame
        let window = windows.firstMatch.frame
        let x = max(frame.minX - 12, window.minX + 4)
        coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: frame.midY)).tap()
    }

    /// A hold on the picture opens the small menu at the finger (`editor.holdMenu`). Holds at `point`, waits for the
    /// menu, and taps Copy words when the menu has it. Without it the hold was not on words: the menu is put away with
    /// a tap on the page, and this returns false.
    @discardableResult
    func holdAndCopyWords(at point: XCUICoordinate) -> Bool {
        point.press(forDuration: 1.2)
        XCTAssertTrue(anyElement("editor.holdMenu").waitForExistence(timeout: 5), "A hold opens the menu")
        let copyWords = buttons["hold.copyWords"]
        guard copyWords.waitForExistence(timeout: 2) else {
            tapMargin()
            return false
        }
        copyWords.tap()
        return true
    }

    /// Opens the action row's More: Add screenshot and Recent take the tray. Waits for its line of help.
    @discardableResult
    func openMore(timeout: TimeInterval = 5) -> Bool {
        buttons["editor.more"].tap()
        return anyElement("more.hint").waitForExistence(timeout: timeout)
    }

    /// Taps a backdrop in the Backdrop tray's one row (`backdrop.choices`), which scrolls sideways: the row is
    /// dragged by the distance to the swatch until it lies inside the row. A fast swipe coasts a dozen swatches and
    /// stepped past the wallpapers on a phone's width in the share extension (CI run 48589813383), so the drag is
    /// measured and held at its end, like `revealInTray`.
    func tapSwatch(_ identifier: String, timeout: TimeInterval = 10) {
        let swatch = buttons[identifier]
        XCTAssertTrue(swatch.waitForExistence(timeout: timeout), "\(identifier) is in the Backdrop row")
        let row = anyElement("backdrop.choices")
        // The row opens on the picked backdrop, so the swatch may lie either side of it.
        for _ in 0..<12 {
            let visible = row.frame
            let side = swatch.frame
            if swatch.isHittable, side.minX >= visible.minX, side.maxX <= visible.maxX { break }
            // How far the swatch is from the row's middle, and at most most of a row's width per drag.
            let distance = side.midX - visible.midX
            let travel = min(abs(distance), visible.width * 0.7) * (distance < 0 ? -1 : 1)
            let start = coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: visible.midX + travel / 2, dy: visible.midY))
            start.press(
                forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: -travel, dy: 0)),
                withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(swatch.isHittable, "\(identifier) did not scroll into view")
        Thread.sleep(forTimeInterval: 0.5)
        swatch.tap()
    }

    /// Opens a tool tray's own More (`redact.more`, `arrow.more`, `draw.more`, `note.more`, `backdrop.advanced`), where
    /// the sliders, fonts and widths are. Does nothing when it is open already.
    func expandOptions(_ identifier: String) {
        let more = buttons[identifier]
        XCTAssertTrue(more.waitForExistence(timeout: 5), "\(identifier) is in the tray")
        if (more.value as? String) != "Expanded" { more.tap() }
    }

    /// The reverse of `expandOptions`: brings the tray's first two rows back.
    func collapseOptions(_ identifier: String) {
        let more = buttons[identifier]
        XCTAssertTrue(more.waitForExistence(timeout: 5), "\(identifier) is in the tray")
        if (more.value as? String) == "Expanded" { more.tap() }
    }

    /// The tray holds two rows and scrolls to the rest, so a control on a later row needs a drag up inside it. The drag
    /// runs up the tray's leading edge, which holds no control: a swipe from the tray's middle began on a slider, which
    /// took it, so the rows never moved (CI run 48476363439). It is as long as the control is far below the rows.
    func revealInTray(_ element: XCUIElement) {
        let visible = tray.frame
        // The rows end 10 points above the tray's bottom edge.
        let hidden = element.frame.maxY - (visible.maxY - 14)
        guard hidden > 0 else { return }
        let start = coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: visible.minX + 5, dy: visible.maxY - 24))
        // A scroll starts after about 10 points of travel, and the hold at the end keeps it from coasting on.
        start.press(
            forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -(hidden + 12))),
            withVelocity: .slow, thenHoldForDuration: 0.3)
    }
}
