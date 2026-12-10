import SwiftUI

/// Draw, in the dock's tray: Pen, Marker and Eraser in one row of nibs, then the colors of the current one
/// (`StrokeStyleOptions`). More holds the width. While it is open a drag on the image draws a line, or erases. The
/// round buttons at the edge are More, and Delete while a line is picked. Arrows have their own tool (`ArrowPanel`).
struct DrawPanel: View {
    let model: EditorModel

    @State private var showsColors = false
    @State private var showsMore = false

    private var isErasing: Bool { model.drawMode == .eraser }

    var body: some View {
        ToolTray(isWide: showsColors && !isErasing) {
            if isErasing {
                DrawModeRow(model: model, height: Theme.target)
                hint
            } else {
                if !showsColors, !showsMore { DrawModeRow(model: model, height: Theme.target) }
                StrokeStyleOptions(model: model, showsColors: $showsColors, showsMore: showsMore)
                if showsMore, !showsColors { hint }
            }
        } actions: {
            if !isErasing { TrayMoreButton(isOn: $showsMore, identifier: "draw.more") }
            if model.selectedStroke != nil {
                BarDeleteButton(identifier: "stroke.delete") { model.deleteSelectedStroke() }
            }
        }
        .motion(.snappy(duration: 0.2), value: model.selectedStrokeID)
        .motion(.snappy(duration: 0.2), value: model.drawMode)
        .motion(.snappy(duration: 0.2), value: showsColors)
        .motion(.snappy(duration: 0.2), value: showsMore)
        .onChange(of: model.drawMode) { showsColors = false }
    }

    private var hint: some View {
        TrayHint(text: model.drawMode.hint(hasBackdrop: model.document.backdrop != nil), identifier: "draw.hint")
    }
}
