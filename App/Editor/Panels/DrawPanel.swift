import SwiftUI

/// Draw: Pen, Marker, Arrow and Eraser in one row of nibs, then what the current one takes. While it is open a drag on
/// the image draws a line or an arrow, or erases. How a line or an arrow looks uses the same inline controls as its
/// own bar on the image.
struct DrawPanel: View {
    let model: EditorModel

    @State private var showsColors = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                PanelHeader(title: Theme.headline("Draw ", bold: "on it")) {
                    if model.selectedArrow != nil {
                        PanelPillButton(title: "Delete", role: .destructive) { model.deleteSelectedArrow() }
                            .accessibilityIdentifier("arrow.delete")
                    } else if model.selectedStroke != nil {
                        PanelPillButton(title: "Delete", role: .destructive) { model.deleteSelectedStroke() }
                            .accessibilityIdentifier("stroke.delete")
                    }
                    PanelDoneButton { model.panel = nil }
                }

                DrawModeRow(model: model)

                switch model.drawMode {
                case .pen, .marker:
                    StrokeStyleOptions(model: model, showsColors: $showsColors)
                case .arrow:
                    ArrowStyleOptions(model: model, showsColors: $showsColors)
                    addArrowButton
                case .eraser:
                    EmptyView()
                }

                Text(model.drawMode.hint)
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(model.drawMode == .arrow ? "arrow.hint" : "draw.hint")
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .motion(.snappy, value: model.selectedArrowID)
        .motion(.snappy, value: model.selectedStrokeID)
        .motion(.snappy, value: model.drawMode)
        .motion(.snappy, value: showsColors)
        .onChange(of: model.drawMode) { showsColors = false }
    }

    private var addArrowButton: some View {
        Button {
            model.addArrow()
        } label: {
            Label("Add an arrow", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: Theme.target)
                .background(Theme.softFill, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier("arrow.add")
    }
}
