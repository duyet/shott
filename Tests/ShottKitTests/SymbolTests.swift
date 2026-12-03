import Testing
import UIKit
@testable import Shott

/// A misspelled SF Symbol name draws nothing, with no error. Every symbol the editor names must exist.
struct SymbolTests {
    @Test(
        arguments: EditorTool.allCases.map(\.symbol) + RedactScope.allCases.map(\.symbol) + [
            "eraser.fill", "trash", "rotate.right", "plus", "wand.and.sparkles", "slider.horizontal.3",
        ])
    func symbolExists(name: String) {
        #expect(UIImage(systemName: name) != nil, "No SF Symbol named \(name)")
    }
}
