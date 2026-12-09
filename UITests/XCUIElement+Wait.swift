import XCTest

extension XCUIElement {
    /// A tap reaches the accessibility tree a moment later, so on a loaded runner a check made right after it can
    /// still read the old state. Waits until the element reads as selected.
    func waitUntilSelected(timeout: TimeInterval = 5) -> Bool {
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: self)
        return XCTWaiter.wait(for: [selected], timeout: timeout) == .completed
    }
}
