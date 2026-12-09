import SwiftUI

/// Draw: Pen, Marker and Eraser in one row of nibs, then what the current one takes. While it is open a drag on the
/// image draws a line, or erases. How a line looks uses the same inline controls as its own bar on the image. Arrows
/// have their own tool (`ArrowPanel`).
struct DrawPanel: View {
    let model: EditorModel

    @State private var showsColors = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                PanelHeader(title: Theme.headline("Draw ", bold: "on it")) {
                    if model.selectedStroke != nil {
                        PanelPillButton(title: "Delete", role: .destructive) { model.deleteSelectedStroke() }
                            .accessibilityIdentifier("stroke.delete")
                    }
                    PanelDoneButton { model.panel = nil }
                }

                DrawModeRow(model: model)

                switch model.drawMode {
                case .pen, .marker:
                    StrokeStyleOptions(model: model, showsColors: $showsColors)
                case .eraser:
                    EmptyView()
                }

                Text(model.drawMode.hint(hasBackdrop: model.document.backdrop != nil))
                    .font(.footnote)
                    .opacity(Theme.mutedOpacity)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("draw.hint")
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .motion(.snappy, value: model.selectedStrokeID)
        .motion(.snappy, value: model.drawMode)
        .motion(.snappy, value: showsColors)
        .onChange(of: model.drawMode) { showsColors = false }
    }
}
