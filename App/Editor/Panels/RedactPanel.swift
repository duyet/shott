import SwiftUI

/// Hide: add a box, find private details, and Copy. How a box hides (style, color, strength) is the box's own bar on
/// the image, so this panel holds it behind one row that starts closed instead of repeating it.
struct RedactPanel: View {
    let model: EditorModel
    let onCopy: () -> Void

    @State private var showsOptions = false
    @State private var showsColors = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                PanelHeader(title: Theme.headline("Hide ", bold: "details")) {
                    if model.selectedRedaction != nil {
                        PanelPillButton(title: "Delete", role: .destructive) { model.deleteSelectedRedaction() }
                            .accessibilityIdentifier("redact.delete")
                    }
                    PanelDoneButton { model.panel = nil }
                }

                RedactScopeToggle(model: model, current: scope, stretches: true)
                optionsRow
                if showsOptions { options }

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

                copyButton

                Text(hint)
                    .font(.footnote)
                    .opacity(Theme.mutedOpacity)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .motion(.snappy, value: model.selectedRedactionID)
        .motion(.snappy, value: showsOptions)
        .motion(.snappy, value: showsColors)
    }

    /// How the picked box hides, or how the next one will. A tap opens the style, strength and colors.
    private var optionsRow: some View {
        Button {
            showsOptions.toggle()
        } label: {
            HStack(spacing: 8) {
                RedactStyleGlyph(style: style, color: Theme.ink)
                    .frame(width: 24, height: 20)
                if style.takesTint {
                    Circle()
                        .fill(tint.color)
                        .overlay { Circle().strokeBorder(Theme.ink.opacity(0.2), lineWidth: 1) }
                        .frame(width: 16, height: 16)
                }
                Text("Style and color")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .rotationEffect(.degrees(showsOptions ? 180 : 0))
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: Theme.target)
            .background(style.pastel.color, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel("Style and color")
        .accessibilityValue(style.takesTint ? "\(style.title), \(tint.title)" : style.title)
        .accessibilityAddTraits(showsOptions ? .isSelected : [])
        .accessibilityIdentifier("redact.panelOptions")
    }

    @ViewBuilder private var options: some View {
        VStack(alignment: .leading, spacing: 8) {
            RedactStylePicker(model: model, current: style)
            if style.takesStrength {
                RedactStrengthSlider(model: model, style: style)
            }
            if style.takesTint {
                if showsColors {
                    RedactColorGrid(model: model, current: tint)
                    PanelPillButton(title: "Fewer colors") { showsColors = false }
                        .accessibilityIdentifier("redact.fewerColors")
                } else {
                    RedactTintPicker(model: model, current: tint) { showsColors = true }
                }
            }
        }
    }

    private var copyButton: some View {
        Button(action: onCopy) {
            Label("Copy", systemImage: "doc.on.doc.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.page)
                .frame(maxWidth: .infinity, minHeight: Theme.target)
                .background(Theme.ink, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier("redact.copy")
    }

    private func action(_ title: String, symbol: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: Theme.target)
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
