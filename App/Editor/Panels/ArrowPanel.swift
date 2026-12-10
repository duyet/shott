import SwiftUI

/// Arrow, in the dock's tray: while it is open a drag on the image draws an arrow. The rows are the four styles and
/// the colors (`ArrowStyleOptions`); More holds the edge and the width. The round buttons at the edge are More, and
/// Delete while an arrow is picked, or Add while none is.
struct ArrowPanel: View {
    let model: EditorModel

    @State private var showsColors = false
    @State private var showsMore = false

    var body: some View {
        ToolTray(isWide: showsColors) {
            ArrowStyleOptions(model: model, showsColors: $showsColors, showsMore: showsMore)
            if showsMore, !showsColors {
                TrayHint(text: Self.hint(hasBackdrop: model.document.backdrop != nil), identifier: "arrow.hint")
            }
        } actions: {
            TrayMoreButton(isOn: $showsMore, identifier: "arrow.more")
            if model.selectedArrow != nil {
                BarDeleteButton(identifier: "arrow.delete") { model.deleteSelectedArrow() }
            } else {
                TrayActionButton(symbol: "plus", label: "Add an arrow", identifier: "arrow.add") { model.addArrow() }
            }
        }
        .motion(.snappy(duration: 0.2), value: model.selectedArrowID)
        .motion(.snappy(duration: 0.2), value: showsColors)
        .motion(.snappy(duration: 0.2), value: showsMore)
    }

    /// With a backdrop the hint says that arrows can start on it too. It is the last row behind More.
    static func hint(hasBackdrop: Bool) -> String {
        hasBackdrop
            ? "Drag anywhere to draw an arrow, from the backdrop too. Drag its ends to aim it and its middle to bend it."
            : "Drag to draw an arrow. Drag its ends to aim it and its middle to bend it."
    }
}
