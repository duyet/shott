import Testing
import UIKit
@testable import Shott

/// A misspelled SF Symbol name draws nothing, with no error. Every symbol the editor names must exist.
struct SymbolTests {
    /// The arrangement and alignment symbols of the layout controls, for every arrangement.
    static let layoutSymbols: [String] = {
        let styles: [String] = Arrangement.Style.allCases.map(\.symbol)
        var aligns: [String] = []
        for style in Arrangement.Style.allCases {
            for align in Arrangement.Align.allCases { aligns.append(align.symbol(for: style)) }
        }
        return styles + aligns
    }()

    @Test(
        arguments: EditorTool.allCases.map(\.symbol) + RedactScope.allCases.map(\.symbol) + Self.layoutSymbols + [
            "eraser.fill", "trash", "rotate.right", "plus", "wand.and.sparkles", "slider.horizontal.3",
            "photo.badge.plus", "photo.badge.arrow.down", "plus.square.on.square", "arrow.left.and.right",
            "arrow.up.and.down.and.arrow.left.and.right", "hand.draw",
        ])
    func symbolExists(name: String) {
        #expect(UIImage(systemName: name) != nil, "No SF Symbol named \(name)")
    }
}
