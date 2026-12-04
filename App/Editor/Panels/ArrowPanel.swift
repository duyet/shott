import SwiftUI

/// Arrow: while it is open a drag on the image draws an arrow. How an arrow looks (style, color, width) uses the same
/// inline controls as the arrow's own bar on the image.
struct ArrowPanel: View {
    let model: EditorModel

    @State private var showsColors = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                PanelHeader(title: Theme.headline("Draw an ", bold: "arrow")) {
                    if model.selectedArrow != nil {
                        PanelPillButton(title: "Delete", role: .destructive) { model.deleteSelectedArrow() }
                            .accessibilityIdentifier("arrow.delete")
                    }
                    PanelDoneButton { model.panel = nil }
                }

                ArrowStyleOptions(model: model, showsColors: $showsColors)

                addButton

                Text(Self.hint)
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("arrow.hint")
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .motion(.snappy, value: model.selectedArrowID)
        .motion(.snappy, value: showsColors)
    }

    private var addButton: some View {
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

    static let hint = "Drag on the image to draw an arrow. Drag its ends to aim it and its middle to bend it."
}
