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
            if style.takesStrength {
                RedactStrengthSlider(model: model, style: style)
            }
            if style.takesTint {
                RedactTintPicker(model: model, current: tint)
            }

            HStack(spacing: 8) {
                action("Add a box", symbol: "plus") {
                    Task { await model.addRedactionBox() }
                }
                .disabled(model.pendingSelection != nil)
                .accessibilityIdentifier("editor.addBox")

                action("Find private", symbol: "wand.and.sparkles") {
                    Task { await model.hidePrivateDetails(reportsNone: true) }
                }
                .disabled(model.isScanning)
                .accessibilityLabel("Hide private details")
                .accessibilityIdentifier("redact.auto")
            }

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

    private func action(_ title: String, symbol: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Theme.ink.opacity(0.07), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
    }

    private var style: RedactStyle { model.selectedRedaction?.style ?? model.redactStyle }
    private var tint: RedactTint { model.selectedRedaction?.tint ?? model.redactTint }
    private var scope: RedactScope { model.selectedRedaction.map { RedactScope($0.target) } ?? model.redactScope }

    private var hint: String {
        "Drag over what you want to hide, or tap a box to change it. \(scope.hint) \(style.hint)"
    }
}
