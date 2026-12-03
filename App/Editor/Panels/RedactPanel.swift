import SwiftUI

struct RedactPanel: View {
    let model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PanelHeader(title: Theme.headline("Hide ", bold: "details")) {
                if model.selectedRedaction != nil {
                    PanelPillButton(title: "Delete", role: .destructive) { model.deleteSelectedRedaction() }
                        .accessibilityIdentifier("redact.delete")
                }
                PanelDoneButton { model.panel = nil }
            }

            RedactScopeToggle(model: model, current: scope, stretches: true)
            RedactStylePicker(model: model, current: style)
            if style == .blur {
                RedactStrengthSlider(model: model)
            }
            if style != .pixelate {
                RedactTintPicker(model: model, current: tint)
            }

            Button {
                Task { await model.addRedactionBox() }
            } label: {
                Label("Add a box", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(Theme.ink.opacity(0.07), in: .capsule)
                    .contentShape(.capsule)
            }
            .buttonStyle(PressScaleButtonStyle())
            .disabled(model.pendingSelection != nil)
            .accessibilityIdentifier("editor.addBox")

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

    private var style: RedactStyle { model.selectedRedaction?.style ?? model.redactStyle }
    private var tint: RedactTint { model.selectedRedaction?.tint ?? model.redactTint }
    private var scope: RedactScope { model.selectedRedaction.map { RedactScope($0.target) } ?? model.redactScope }

    private var hint: String {
        "Drag over what you want to hide, or tap a box to change it. \(scope.hint) \(style.hint)"
    }
}
