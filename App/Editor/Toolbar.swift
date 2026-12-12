import SwiftUI

extension EditorTool {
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

struct EditorTools: View {
    let model: EditorModel
    @Binding var coach: EditorTool?
    var axis: Axis = .horizontal
    var showsLabels = true
    /// Off while Copy finishes or another edit opens, so a tap cannot open a panel over the way out.
    var isEnabled = true

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if axis == .horizontal {
                ScrollView(.horizontal) {
                    HStack(spacing: 0) { cells }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            } else {
                VStack(spacing: 2) { cells }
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

    /// The six tools, then Add while the edit has room for another screenshot (never in the share extension).
    @ViewBuilder private var cells: some View {
        let count = EditorTool.allCases.count + (model.canAddImages ? 1 : 0)
        ForEach(EditorTool.allCases) { tool in
            sized(cell(tool), count: count)
        }
        if model.canAddImages {
            sized(addCell, count: count)
        }
    }

    /// How wide a tool is in a row that holds `count` of them. Seven share a wide dock. A narrower one shows six and
    /// half of the seventh, so the row reads as one that scrolls sideways.
    nonisolated static func cellWidth(inRow row: CGFloat, count: Int) -> CGFloat {
        let shared = row / CGFloat(count)
        return count > 6 && shared < 56 ? row / 6.5 : shared
    }

    @ViewBuilder private func sized(_ cell: some View, count: Int) -> some View {
        if axis == .horizontal {
            cell.containerRelativeFrame(.horizontal) { row, _ in Self.cellWidth(inRow: row, count: count) }
        } else {
            cell
        }
    }

    private var showsCellLabels: Bool { showsLabels && axis == .horizontal && !isLarge }

    private var addCell: some View {
        AddImagesButton(model: model) {
            ToolCell(
                symbol: "photo.badge.plus", title: "Add", isInUse: false, isOpen: false, showsLabel: showsCellLabels,
                axis: axis, isLarge: isLarge)
        }
        .buttonStyle(ToolButtonStyle())
        .accessibilityIdentifier("tool.add")
    }

    private func cell(_ tool: EditorTool) -> some View {
        let isInUse = model.isInUse(tool)
        let isOpen = model.trayTool == tool
        return Button {
            // A hold shows the coach, and the finger lifting after it must not open the tool too.
            guard coach == nil else { return }
            model.toggleInDock(tool)
        } label: {
            ToolCell(
                symbol: tool.symbol, title: tool.title, isInUse: isInUse, isOpen: isOpen, showsLabel: showsCellLabels,
                axis: axis, isLarge: isLarge)
        }
        .buttonStyle(ToolButtonStyle(pressed: tool.pastel.color, isOpen: isOpen))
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
    let symbol: String
    let title: String
    let isInUse: Bool
    let isOpen: Bool
    let showsLabel: Bool
    let axis: Axis
    let isLarge: Bool

    var body: some View {
        VStack(spacing: 1) {
            ToolLabel(symbol: symbol, title: showsLabel ? title : nil, isLarge: isLarge)
            if showsLabel { dotSlot }
        }
        .padding(.vertical, 4)
        .frame(
            minWidth: axis == .horizontal ? 36 : Theme.target, maxWidth: axis == .horizontal ? .infinity : Theme.target,
            minHeight: axis == .horizontal ? (isLarge ? 56 : 46) : Theme.target,
            maxHeight: axis == .horizontal ? nil : Theme.target
        )
        .overlay(alignment: .bottom) {
            if !showsLabel { dotSlot.padding(.bottom, 3) }
        }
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
                    .scrollTargetLayout()
                    .frame(maxWidth: .infinity)
                    .padding(.leading, isWide ? 4 : TrayMetrics.padding)
            }
            // The rows stop on a row's edge, so a scroll never leaves one cut in half at the top.
            .scrollTargetBehavior(.viewAligned)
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

struct TrayActionButton: View {
    let symbol: String
    let label: String
    let identifier: String
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
        }
        .buttonStyle(IconButtonStyle(isOn: isOn))
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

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
        }
        .buttonStyle(CapsuleButtonStyle(kind: .ink))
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
        }
        .buttonStyle(CapsuleButtonStyle(isDestructive: role == .destructive))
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
                .buttonStyle(PressScaleButtonStyle())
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
