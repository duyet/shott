import SwiftUI

extension EditorTool {
    /// Each tool keeps one pastel, the way each Home tile does.
    var pastel: Theme.Pastel {
        switch self {
        case .backdrop: .lavender
        case .crop: .mustard
        case .redact: .mint
        case .text: .blush
        }
    }
}

extension RedactStyle {
    var pastel: Theme.Pastel {
        switch self {
        case .blur: .lavender
        case .pixelate: .mustard
        case .erase: .mint
        }
    }
}

/// The four tools, as ink symbols on the white bar. A tap opens the tool. A hold shows its name and a short demo.
struct EditorTools: View {
    let model: EditorModel
    @Binding var coach: EditorTool?

    var body: some View {
        HStack(spacing: 6) {
            ForEach(EditorTool.allCases) { tool in
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                Image(systemName: tool.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 42, height: 42)
                    .background(Theme.surface, in: shape)
                    .overlay { shape.strokeBorder(Theme.hairline, lineWidth: 1) }
                    .contentShape(shape)
                    .gesture(hold(tool).exclusively(before: tap(tool)))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(tool.title)
                    .accessibilityHint("Hold to see how \(tool.title) works")
                    .accessibilityIdentifier("tool.\(tool.rawValue)")
            }
        }
    }

    private func tap(_ tool: EditorTool) -> some Gesture {
        TapGesture().onEnded { model.open(tool) }
    }

    private func hold(_ tool: EditorTool) -> some Gesture {
        LongPressGesture(minimumDuration: 0.45).onEnded { _ in coach = tool }
    }
}

/// A panel's top row: a light-and-bold title, then the panel's own buttons.
struct PanelHeader<Trailing: View>: View {
    let title: Text
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            title
                .font(.system(.title3, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            trailing
        }
    }
}

/// Done, for the tool panels: an ink capsule, like the primary action on Home.
struct PanelDoneButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Done")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.page)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background(Theme.ink, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier("panel.done")
    }
}

/// A soft capsule control for the panels' secondary buttons, such as Reset and Remove.
struct PanelPillButton: View {
    let title: String
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(role == .destructive ? Color.red : Theme.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(Theme.ink.opacity(0.07), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
    }
}

/// A segmented control in the Home style: the choice is an ink capsule on a soft track.
struct PastelSegmented<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let isSelected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(isSelected ? Theme.page : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background {
                            if isSelected { Capsule().fill(Theme.ink) }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.ink.opacity(0.07), in: .capsule)
        .animation(.snappy(duration: 0.2), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}
