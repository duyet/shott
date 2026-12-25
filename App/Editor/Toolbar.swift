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
    /// The width the dock gives the row, which the dock measures. Zero until then, and in the rail.
    var rowWidth: CGFloat = 0
    /// Off while Copy finishes or another edit opens, so a tap cannot open a panel over the way out.
    var isEnabled = true

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if axis == .vertical {
                VStack(spacing: 2) { cells(width: nil) }
            } else if let width = Self.scrollingCellWidth(inRow: rowWidth, count: count) {
                // Each tool has a set width, from the width the dock measured. Sized from the scroll view
                // (containerRelativeFrame), the tools' accessibility frames sat half a tool off what was drawn once
                // the accessibility audit had changed the text size, and a tap aimed at Hide missed it (CI run
                // 48975801065).
                ScrollView(.horizontal) {
                    HStack(spacing: 0) { cells(width: width) }
                }
                .scrollIndicators(.hidden)
            } else {
                HStack(spacing: 0) { cells(width: nil) }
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

    private var count: Int { EditorTool.allCases.count + (model.canAddImages ? 1 : 0) }

    /// The six tools, then Add while the edit has room for another screenshot (never in the share extension). With
    /// no `width` they share their stack.
    @ViewBuilder private func cells(width: CGFloat?) -> some View {
        ForEach(EditorTool.allCases) { tool in
            cell(tool).frame(width: width)
        }
        if model.canAddImages {
            addCell.frame(width: width)
        }
    }

    /// How wide a tool is in a row of `count` that scrolls sideways: the row shows six and half of the seventh, so
    /// it reads as one that scrolls. Nil where the tools share the row with no scroll view: six tools, a dock with
    /// 56 points for each of seven, and a row not measured yet.
    nonisolated static func scrollingCellWidth(inRow row: CGFloat, count: Int) -> CGFloat? {
        count > 6 && row > 0 && row / CGFloat(count) < 56 ? row / 6.5 : nil
    }

    private var showsCellLabels: Bool { showsLabels && axis == .horizontal && !isLarge }

    @ViewBuilder private var addCell: some View {
        if model.document.images.count > 1 {
            screenshotsCell
        } else {
            AddImagesButton(model: model) {
                ToolCell(
                    symbol: "photo.badge.plus", title: "Add", isInUse: false, isOpen: false,
                    showsLabel: showsCellLabels, axis: axis, isLarge: isLarge)
            }
            .buttonStyle(ToolButtonStyle())
            .accessibilityIdentifier("tool.add")
        }
    }

    /// With two or more screenshots Add opens their list and layout. With one it still adds the next one.
    private var screenshotsCell: some View {
        let isOpen = model.showsScreenshots && model.panel == nil
        return Button {
            guard coach == nil else { return }
            model.toggleScreenshots()
        } label: {
            ToolCell(
                symbol: "photo.badge.plus", title: "Add", isInUse: false, isOpen: isOpen, showsLabel: showsCellLabels,
                axis: axis, isLarge: isLarge)
        }
        .buttonStyle(ToolButtonStyle(pressed: Theme.Pastel.sky.color, isOpen: isOpen))
        .accessibilityLabel("Screenshots")
        .accessibilityHint(isOpen ? "Closes the screenshots" : "Shows the screenshots and their layout")
        .accessibilityAddTraits(isOpen ? .isSelected : [])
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

/// One tool: its symbol, its name when there is room, and the in-use dot on the symbol's corner, so no cell keeps a
/// slot for a dot it may never draw.
private struct ToolCell: View {
    let symbol: String
    let title: String
    let isInUse: Bool
    let isOpen: Bool
    let showsLabel: Bool
    let axis: Axis
    let isLarge: Bool

    var body: some View {
        ToolLabel(symbol: symbol, title: showsLabel ? title : nil, isLarge: isLarge)
            .overlay(alignment: .topTrailing) {
                if isInUse {
                    Circle()
                        .fill(isOpen ? Theme.page : Theme.ink)
                        .frame(width: 5, height: 5)
                        .offset(x: 3, y: -1)
                        .motionTransition(.scale.combined(with: .opacity))
                }
            }
            .padding(.vertical, 4)
            .frame(
                minWidth: axis == .horizontal ? 36 : Theme.target,
                maxWidth: axis == .horizontal ? .infinity : Theme.target,
                minHeight: axis == .horizontal ? (isLarge ? 56 : Theme.target) : Theme.target,
                maxHeight: axis == .horizontal ? nil : Theme.target
            )
            .motion(value: isInUse)
    }
}

enum TrayMetrics {
    static let gap: CGFloat = 8
    static let padding: CGFloat = 10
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
