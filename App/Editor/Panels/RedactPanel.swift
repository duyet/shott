import SwiftUI

struct RedactPanel: View {
    let model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelHeader(title: Theme.headline("Hide ", bold: "details")) {
                if model.selectedRedaction != nil {
                    PanelPillButton(title: "Delete", role: .destructive) { model.deleteSelectedRedaction() }
                        .accessibilityIdentifier("redact.delete")
                }
                PanelDoneButton { model.panel = nil }
            }

            RedactModePicker(model: model)

            Text(hint)
                .font(.footnote)
                .opacity(0.6)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .frame(maxHeight: .infinity, alignment: .top)
        .animation(.snappy, value: model.selectedRedactionID)
    }

    private var hint: String {
        let kind = model.selectedRedaction.map { RedactKind($0.mode) } ?? model.redactKind
        return "Drag over what you want to hide, or tap a box to change it. \(kind.hint)"
    }
}
