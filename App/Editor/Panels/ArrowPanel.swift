import SwiftUI

/// Arrow: while it is open a drag on the image draws an arrow. How an arrow looks uses the same inline controls as the
/// arrow's own bar on the image.
struct ArrowPanel: View {
    let model: EditorModel

    @State private var showsColors = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                PanelHeader(title: Theme.headline("Point ", bold: "at it")) {
                    if model.selectedArrow != nil {
                        PanelPillButton(title: "Delete", role: .destructive) { model.deleteSelectedArrow() }
                            .accessibilityIdentifier("arrow.delete")
                    }
                    PanelDoneButton { model.panel = nil }
                }

                ArrowStyleOptions(model: model, showsColors: $showsColors)

                addArrowButton

                Text(Self.hint(hasBackdrop: model.document.backdrop != nil))
                    .font(.footnote)
                    .opacity(Theme.mutedOpacity)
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

    /// With a backdrop the hint says that arrows can start on it too.
    static func hint(hasBackdrop: Bool) -> String {
        hasBackdrop
            ? "Drag anywhere to draw an arrow, from the backdrop too. Drag its ends to aim it and its middle to bend it."
            : "Drag to draw an arrow. Drag its ends to aim it and its middle to bend it."
    }
}
