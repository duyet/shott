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

/// The six tools on the dock, each an ink symbol over its name. A small ink dot under a tool says the edit uses it, the
/// tool whose options the tray shows sits on an ink ground, and a pressed one on its own pastel. A tap opens a tool,
/// or puts away the one the tray shows (`EditorModel.toggleInDock`). A hold shows its name and a short demo.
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
        .motion(.snappy(duration: 0.2), value: model.trayTool)
        .sensoryFeedback(.selection, trigger: model.trayTool)
    }

    /// The rail keeps its size at every text size. The bar's symbols grow at the accessibility sizes instead of its
    /// names, which hide there.
    private var isLarge: Bool { axis == .horizontal && dynamicTypeSize.isAccessibilitySize }

    private func cell(_ tool: EditorTool) -> some View {
        let isInUse = model.isInUse(tool)
        let isOpen = model.trayTool == tool
        return Button {
            // A hold shows the coach, and the finger lifting after it must not open the tool too.
            guard coach == nil else { return }
            model.toggleInDock(tool)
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
            minHeight: axis == .horizontal ? (isLarge ? 56 : 46) : Theme.target,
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

/// The dock's tray keeps one size: two 44 point rows, the gap between them and the padding around them.
enum TrayMetrics {
    static let gap: CGFloat = 8
    static let padding: CGFloat = 10
    static let height: CGFloat = 2 * Theme.target + gap + 2 * padding
}

/// A tool's options in the dock's tray: rows that scroll inside the tray's fixed height, two in view at the standard
/// text sizes and about one at the accessibility sizes, and the tool's one or two round buttons in a column at the
/// trailing edge, always in view (More on top, then Delete or Add). `isWide` gives the rows the whole tray, for the
/// fuller set of colors. The tray's leading edge is part of the scroll view, so a swipe that starts there scrolls the
/// rows even where sliders fill them.
struct ToolTray<Rows: View, Actions: View>: View {
    let isWide: Bool
    let rows: Rows
    let actions: Actions

    init(isWide: Bool = false, @ViewBuilder rows: () -> Rows, @ViewBuilder actions: () -> Actions) {
        self.isWide = isWide
        self.rows = rows()
        self.actions = actions()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            ScrollView {
                VStack(alignment: .leading, spacing: TrayMetrics.gap) { rows }
                    .frame(maxWidth: .infinity)
                    .padding(.leading, isWide ? 4 : TrayMetrics.padding)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            if !isWide, Actions.self != EmptyView.self {
                VStack(spacing: TrayMetrics.gap) { actions }
                    .frame(width: Theme.target)
            }
        }
        .padding(.vertical, TrayMetrics.padding)
        .padding(.trailing, isWide ? 4 : TrayMetrics.padding)
    }
}

extension ToolTray where Actions == EmptyView {
    init(@ViewBuilder rows: () -> Rows) {
        self.init(rows: rows) { EmptyView() }
    }
}

/// A round button in the column at the trailing edge of the dock's tray: More, add one, find private details, turn,
/// reset. `isOn` fills it ink, as More is while its rows show.
struct TrayActionButton: View {
    let symbol: String
    let label: String
    let identifier: String
    var isOn = false
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isOn ? Theme.page : Theme.ink)
                .frame(width: Theme.target, height: Theme.target)
                .background(isOn ? Theme.ink : Theme.softFill, in: .circle)
                .contentShape(.circle)
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

/// The tray's More: the options that do not fit its two rows wait behind it. A second tap brings the first rows back.
struct TrayMoreButton: View {
    @Binding var isOn: Bool
    let identifier: String

    var body: some View {
        TrayActionButton(symbol: "ellipsis", label: "More options", identifier: identifier, isOn: isOn) {
            isOn.toggle()
        }
        .accessibilityValue(isOn ? "Expanded" : "Collapsed")
    }
}

/// One line of help in a row of the dock's tray.
struct TrayHint: View {
    let text: String
    let identifier: String

    var body: some View {
        Text(text)
            .font(.footnote)
            .opacity(Theme.mutedOpacity)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: Theme.target, alignment: .leading)
            .padding(.horizontal, 6)
            .accessibilityIdentifier(identifier)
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
    /// 44 points tall in all, for a row of the dock's tray. The ink capsule is drawn smaller, and each option still
    /// takes touches over the whole height.
    var isCompact = false

    private static var inset: CGFloat { 3 }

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
                        .frame(maxWidth: .infinity, minHeight: Theme.target - (isCompact ? 2 * Self.inset : 0))
                        .background {
                            if isSelected { Capsule().fill(Theme.ink) }
                        }
                        .padding(.vertical, isCompact ? Self.inset : 0)
                        .contentShape(isCompact ? AnyShape(Rectangle()) : AnyShape(Capsule()))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, Self.inset)
        .padding(.vertical, isCompact ? 0 : Self.inset)
        .background(Theme.softFill, in: .capsule)
        .motion(.snappy(duration: 0.2), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}
