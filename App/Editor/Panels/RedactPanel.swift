import SwiftUI

/// Hide: add a box, find private details, and Copy. How a box hides (style, color, strength) uses the same inline
/// controls as the box's own bar on the image.
struct RedactPanel: View {
    let model: EditorModel
    let onCopy: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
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

                RedactScopeToggle(model: model, current: scope)
                RedactStyleOptions(model: model, style: style, tint: tint, showsColors: $showsColors)

                actions

                copyButton

                if Self.showsHint(for: style) {
                    Text(Self.hint)
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("redact.hint")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .motion(.snappy, value: model.selectedRedactionID)
        .motion(.snappy, value: showsColors)
    }

    /// Side by side at normal sizes, stacked at accessibility sizes so neither label touches its capsule edge.
    private var actions: some View {
        let layout: AnyLayout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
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
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: Theme.target)
                .background(Theme.softFill, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
    }

    private var style: RedactStyle { model.activeRedact.style }
    private var tint: RedactTint { model.activeRedact.tint }
    private var scope: RedactScope { model.activeRedact.scope }

    /// The strength slider fills the 340 point panel, so the hint would be cut through its line. Only the styles with
    /// no slider have room for it.
    static func showsHint(for style: RedactStyle) -> Bool { !style.takesStrength }

    /// One sentence at full ink: the scope and style already show on the controls above.
    static let hint = "Drag over what you want to hide, or tap a box to change it."
}
