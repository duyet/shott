import Testing
import UIKit
@testable import Shott

/// A misspelled SF Symbol name draws nothing, with no error. Every symbol the editor names must exist.
struct SymbolTests {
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
            "chevron.backward", "chevron.up", "chevron.down", "arrow.uturn.backward", "arrow.uturn.forward",
            "ellipsis", "doc.on.doc", "checkmark", "square.and.arrow.up", "square.and.arrow.down", "square.stack",
            "gearshape", "pencil", "pencil.tip", "keyboard.chevron.compact.down", "arrow.counterclockwise",
            "arrow.left.arrow.right", "circle.slash", "arrow.up.right", "text.alignleft", "text.aligncenter",
            "text.alignright", "textformat.size.smaller", "textformat.size.larger", "arrow.up.to.line",
            "arrow.down.to.line",
        ])
    func symbolExists(name: String) {
        #expect(UIImage(systemName: name) != nil, "No SF Symbol named \(name)")
    }
}
