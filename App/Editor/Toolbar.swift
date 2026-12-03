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
        case .solid: .blush
        case .erase: .mint
        }
    }
}

/// The four tools and auto-hide, as plain ink symbols on the bar. A tap opens the tool. A hold shows its name and a
/// short demo.
struct EditorTools: View {
    let model: EditorModel
    @Binding var coach: EditorTool?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(EditorTool.allCases) { tool in
                Image(systemName: tool.symbol)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .frame(width: Theme.target, height: Theme.target)
                    .contentShape(.rect)
                    .gesture(hold(tool).exclusively(before: tap(tool)))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(tool.title)
                    .accessibilityHint("Opens \(tool.title)")
                    .accessibilityAction { model.open(tool) }
                    .accessibilityAction(named: "How it works") { coach = tool }
                    .accessibilityIdentifier("tool.\(tool.rawValue)")
            }
            AutoHideButton(model: model)
        }
    }

    private func tap(_ tool: EditorTool) -> some Gesture {
        TapGesture().onEnded { model.open(tool) }
    }

    private func hold(_ tool: EditorTool) -> some Gesture {
        LongPressGesture(minimumDuration: 0.45).onEnded { _ in coach = tool }
    }
}

/// Finds private details (emails, phone and card numbers, codes, keys) in the whole picture and hides them. A new
/// screenshot gets this on open; the button runs it again, for instance after a crop or a turn.
struct AutoHideButton: View {
    let model: EditorModel

    var body: some View {
        Button {
            Task { await model.hidePrivateDetails(reportsNone: true) }
        } label: {
            ZStack {
                if model.isScanning {
                    ProgressView()
                        .tint(Theme.ink)
                } else {
                    Image(systemName: "wand.and.sparkles")
                        .font(.system(size: 19, weight: .medium))
                }
            }
            .foregroundStyle(Theme.ink)
            .frame(width: Theme.target, height: Theme.target)
            .contentShape(.rect)
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(model.isScanning)
        .accessibilityLabel("Hide private details")
        .accessibilityHint("Finds emails, phone and card numbers, codes and keys, and hides them")
        .accessibilityIdentifier("editor.autoHide")
    }
}

/// A panel's top row: a light-and-bold title, then the panel's own buttons.
struct PanelHeader<Trailing: View>: View {
    let title: Text
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At the accessibility sizes the buttons would squeeze the title, so they move under it.
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                heading
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    trailing
                }
            }
        } else {
            HStack(spacing: 8) {
                heading
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                trailing
            }
        }
    }

    private var heading: some View {
        title
            .font(.system(.title3, design: .rounded))
            .accessibilityAddTraits(.isHeader)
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
                .frame(minHeight: Theme.target)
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
                .foregroundStyle(role == .destructive ? Theme.danger : Theme.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: Theme.target)
                .background(Theme.softFill, in: .capsule)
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
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 8)
                        .foregroundStyle(isSelected ? Theme.page : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: Theme.target)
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
        .background(Theme.softFill, in: .capsule)
        .motion(.snappy(duration: 0.2), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}
