import SwiftUI

/// Hide, in the dock's tray: Text or Area with the four styles, then the colors (`RedactStyleOptions`). More holds a
/// blur's strength, Add a box and Find private. The round buttons at the edge are More, and Delete while a box is
/// picked, or Find private while none is.
struct RedactPanel: View {
    let model: EditorModel

    @State private var showsColors = false
    @State private var showsMore = false

    var body: some View {
        let (style, scope, tint, _) = model.activeRedact
        ToolTray(isWide: showsColors && style.takesTint) {
            RedactStyleOptions(
                model: model, style: style, scope: scope, tint: tint, showsColors: $showsColors, showsMore: showsMore)
            if showsMore, !(showsColors && style.takesTint) {
                if Self.showsHint(for: style) { TrayHint(text: Self.hint, identifier: "redact.hint") }
                HStack(spacing: 8) {
                    PanelPillButton(title: "Add a box") { Task { await model.addRedactionBox() } }
                        .disabled(model.pendingSelection != nil)
                        .accessibilityIdentifier("editor.addBox")
                    if model.selectedRedaction != nil {
                        PanelPillButton(title: "Find private") { findPrivate() }
                            .disabled(model.isScanning)
                            .accessibilityLabel("Hide private details")
                            .accessibilityIdentifier("redact.auto")
                    }
                    Spacer(minLength: 0)
                }
            }
        } actions: {
            TrayMoreButton(isOn: $showsMore, identifier: "redact.more")
            if model.selectedRedaction != nil {
                BarDeleteButton(identifier: "redact.delete") { model.deleteSelectedRedaction() }
            } else {
                TrayActionButton(symbol: "wand.and.sparkles", label: "Hide private details", identifier: "redact.auto")
                {
                    findPrivate()
                }
                .disabled(model.isScanning)
            }
        }
        .motion(.snappy(duration: 0.2), value: model.selectedRedactionID)
        .motion(.snappy(duration: 0.2), value: showsColors)
        .motion(.snappy(duration: 0.2), value: showsMore)
    }

    private func findPrivate() {
        Task { await model.hidePrivateDetails(reportsNone: true) }
    }

    /// Only the styles with no strength to set have a free row behind More for the hint.
    static func showsHint(for style: RedactStyle) -> Bool { !style.takesStrength }

    /// One sentence at full ink: the scope and style already show on the controls.
    static let hint = "Tap a word or drag over an area to hide it, or tap a box to change it."
}
