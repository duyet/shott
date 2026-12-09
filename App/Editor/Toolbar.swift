import SwiftUI

extension EditorTool {
    /// Each tool keeps one pastel, the way each Home tile does. It shows while a finger is on the tool. Draw and Arrow
    /// are one family.
    var pastel: Theme.Pastel {
        switch self {
        case .backdrop: .lavender
        case .crop: .mustard
        case .redact: .mint
        case .draw, .arrow: .blush
        case .text: .sky
        }
    }
}

/// The six tools on the bar, each an ink symbol over its name. A small ink dot under a tool says the edit uses it, the
/// open tool sits on an ink ground, and a pressed one on its own pastel. A tap opens a tool or closes the open one. A
/// hold shows its name and a short demo.
struct EditorTools: View {
    let model: EditorModel
    @Binding var coach: EditorTool?
    /// A row in the bar, or a column in the rail of a phone on its side.
    var axis: Axis = .horizontal
    /// The names under the symbols. The bar hides them where it is too narrow.
    var showsLabels = true
    /// Off while Copy finishes or another edit opens, so a tap cannot open a panel over the way out.
    var isEnabled = true

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let stack = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 2))
        stack {
            ForEach(EditorTool.allCases) { tool in
                cell(tool)
            }
        }
        .opacity(isEnabled ? 1 : 0.4)
        .allowsHitTesting(isEnabled)
        .motion(.snappy(duration: 0.2), value: model.panel)
        .sensoryFeedback(.selection, trigger: model.panel)
    }

    /// The rail keeps its size at every text size. The bar's symbols grow at the accessibility sizes instead of its
    /// names, which hide there.
    private var isLarge: Bool { axis == .horizontal && dynamicTypeSize.isAccessibilitySize }

    private func cell(_ tool: EditorTool) -> some View {
        let isInUse = model.isInUse(tool)
        let isOpen = model.panel == tool
        return Button {
            // A hold shows the coach, and the finger lifting after it must not open the tool too.
            guard coach == nil else { return }
            model.toggle(tool)
        } label: {
            ToolCell(
                tool: tool, isInUse: isInUse, isOpen: isOpen,
                showsLabel: showsLabels && axis == .horizontal && !isLarge,
                axis: axis, isLarge: isLarge)
        }
        .buttonStyle(ToolCellStyle(pastel: tool.pastel.color, isOpen: isOpen))
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in coach = tool })
        .accessibilityLabel(tool.title)
        .accessibilityValue(Self.value(isOpen: isOpen, isInUse: isInUse))
        .accessibilityHint(isOpen ? "Closes \(tool.title)" : "Opens \(tool.title)")
        .accessibilityAddTraits(isOpen ? .isSelected : [])
        .accessibilityAction(named: "How it works") { coach = tool }
        .accessibilityIdentifier("tool.\(tool.rawValue)")
    }

    static func value(isOpen: Bool, isInUse: Bool) -> String {
        switch (isOpen, isInUse) {
        case (true, true): "Open, in use"
        case (true, false): "Open"
        case (false, true): "In use"
        case (false, false): ""
        }
    }
}

/// One tool: its symbol, its name when there is room, and the slot of the in-use dot, which is always there so the
/// cell never changes height.
private struct ToolCell: View {
    let tool: EditorTool
    let isInUse: Bool
    let isOpen: Bool
    let showsLabel: Bool
    let axis: Axis
    let isLarge: Bool

    var body: some View {
        VStack(spacing: 1) {
            Image(systemName: tool.symbol)
                .font(.system(size: isLarge ? 26 : 20, weight: isLarge ? .semibold : .medium))
                .frame(height: isLarge ? 32 : 24)
            if showsLabel {
                Text(tool.title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .dynamicTypeSize(...DynamicTypeSize.large)
                dotSlot
            }
        }
        .padding(.vertical, 4)
        .frame(
            minWidth: axis == .horizontal ? 36 : Theme.target, maxWidth: axis == .horizontal ? .infinity : Theme.target,
            minHeight: axis == .horizontal ? (isLarge ? 56 : 52) : Theme.target,
            maxHeight: axis == .horizontal ? nil : Theme.target
        )
        // Without a name the dot sits near the cell's bottom edge.
        .overlay(alignment: .bottom) {
            if !showsLabel { dotSlot.padding(.bottom, 3) }
        }
        .foregroundStyle(isOpen ? Theme.page : Theme.ink)
        .contentShape(.rect)
        .motion(value: isInUse)
    }

    private var dotSlot: some View {
        ZStack {
            if isInUse {
                Circle()
                    .fill(isOpen ? Theme.page : Theme.ink)
                    .frame(width: 5, height: 5)
                    .motionTransition(.scale.combined(with: .opacity))
            }
        }
        .frame(height: 5)
    }
}

/// The open tool sits on an ink ground. A pressed one sits on its pastel and shrinks a little; an open one only
/// shrinks.
private struct ToolCellStyle: ButtonStyle {
    let pastel: Color
    let isOpen: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        configuration.label
            .background {
                if isOpen {
                    shape.fill(Theme.ink)
                } else if configuration.isPressed {
                    shape.fill(pastel)
                }
            }
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .motion(.snappy(duration: 0.15), value: configuration.isPressed)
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
