import SwiftUI

struct RedactPanel: View {
    @Bindable var model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Redact")
                    .font(Theme.title(.title3, weight: .bold))
                Spacer(minLength: 0)
                if model.selectedRedactionID != nil {
                    Button("Delete", role: .destructive) { model.deleteSelectedRedaction() }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .accessibilityIdentifier("redact.delete")
                }
                PanelDoneButton { model.panel = nil }
            }

            Picker("Mode", selection: $model.redactKind) {
                ForEach(RedactKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("redact.mode")

            Text(hint)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .frame(maxHeight: .infinity, alignment: .top)
        .sensoryFeedback(.selection, trigger: model.redactKind)
        .animation(.snappy, value: model.selectedRedactionID)
    }

    private var hint: String {
        switch model.redactKind {
        case .pixelate:
            "Drag over what you want to hide. Pixelated text can sometimes be read back, so use Erase for secrets."
        case .erase:
            "Drag over what you want to hide. Erase fills the area from its edges, and nothing of it is exported."
        case .textOnly: "Drag over an area. Shott erases only the words it finds there and keeps the rest."
        }
    }
}
