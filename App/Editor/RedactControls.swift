import SwiftUI

/// The four ways to hide an area, as pastel tiles. A tap sets the mode for new boxes and switches the selected box.
struct RedactModePicker: View {
    let model: EditorModel

    private var current: RedactKind {
        model.selectedRedaction.map { RedactKind($0.mode) } ?? model.redactKind
    }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(RedactKind.allCases) { kind in
                let isSelected = kind == current
                Button {
                    Task { await model.chooseRedactKind(kind) }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: kind.symbol)
                            .font(.system(size: 18, weight: .semibold))
                        Text(kind.title)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? Theme.page : Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(
                        isSelected ? Theme.ink : kind.pastel.color,
                        in: .rect(cornerRadius: 18, style: .continuous)
                    )
                    .contentShape(.rect(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(PressScaleButtonStyle())
                .disabled(model.pendingSelection != nil)
                .accessibilityLabel(kind.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("redact.mode.\(kind.rawValue)")
            }
        }
        .animation(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }
}

/// Floats above the tools while a box drawn on the image is selected: switch how it hides, or delete it.
struct RedactionBar: View {
    let model: EditorModel

    var body: some View {
        let current = model.selectedRedaction.map { RedactKind($0.mode) } ?? model.redactKind
        HStack(spacing: 6) {
            ForEach(RedactKind.allCases) { kind in
                let isSelected = kind == current
                Button {
                    Task { await model.chooseRedactKind(kind) }
                } label: {
                    Image(systemName: kind.symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isSelected ? Theme.page : Theme.ink)
                        .frame(width: 40, height: 40)
                        .background(isSelected ? Theme.ink : kind.pastel.color, in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(PressScaleButtonStyle())
                .disabled(model.pendingSelection != nil)
                .accessibilityLabel(kind.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("redact.mode.\(kind.rawValue)")
            }

            Text(current.title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .frame(minWidth: 64)
                .contentTransition(.opacity)
                .accessibilityHidden(true)

            Button {
                model.deleteSelectedRedaction()
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.red)
                    .frame(width: 40, height: 40)
                    .background(Theme.ink.opacity(0.07), in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel("Delete")
            .accessibilityIdentifier("redact.delete")
        }
        .padding(6)
        .glassEffect(.regular, in: .capsule)
        .animation(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }
}
