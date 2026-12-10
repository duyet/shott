import SwiftUI

/// How several screenshots sit together: a row, a column, a grid or a cascade, the gap between them, how they line up
/// and whether they share one size. Above the dock, and behind Backdrop's More, so a backdrop and its layout tune
/// together. Each change is one undo step; a slider drag is one too. Reset positions takes back the moves a drag on
/// single screenshots made.
struct LayoutControls: View {
    let model: EditorModel
    /// A card of its own above the dock, or plain rows inside the tray.
    var isCard = true
    /// Rows, or a narrow column beside the tools on a phone on its side.
    var axis: Axis = .horizontal

    private var arrangement: Arrangement { model.document.arrangement }

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 8) {
            styles
            if axis == .horizontal {
                HStack(spacing: 12) {
                    gap
                    aligns
                }
            } else {
                gap
                aligns
            }
            if axis == .horizontal {
                HStack(spacing: 8) {
                    matchSizes
                    resetPositions
                }
            } else {
                matchSizes
                resetPositions
            }
        }
        if isCard {
            content
                .padding(10)
                .frame(maxWidth: axis == .horizontal ? LayoutStyle.barWidth : 200)
                .floatingCard(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("editor.layout")
        } else {
            content
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("backdrop.layout")
        }
    }

    private var styles: some View {
        HStack(spacing: 4) {
            ForEach(Arrangement.Style.allCases, id: \.self) { style in
                choice(
                    symbol: style.symbol, title: style.title, isSelected: arrangement.style == style,
                    identifier: "layout.style.\(style.rawValue)"
                ) {
                    model.apply { $0.arrangement.style = style }
                }
            }
        }
    }

    private var gap: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.left.and.right")
                .font(.footnote.weight(.semibold))
                .accessibilityHidden(true)
            Slider(
                value: Binding(
                    get: { arrangement.gap },
                    set: { value in model.apply { $0.arrangement.gap = value } }),
                in: 0...1,
                onEditingChanged: { editing in
                    if editing { model.beginGesture() } else { model.endGesture() }
                }
            )
            .accessibilityLabel("Gap")
            .accessibilityIdentifier("layout.gap")
        }
        .frame(minHeight: Theme.target)
    }

    private var aligns: some View {
        HStack(spacing: 2) {
            ForEach(Arrangement.Align.allCases, id: \.self) { align in
                choice(
                    symbol: align.symbol(for: arrangement.style), title: align.title,
                    isSelected: arrangement.align == align, identifier: "layout.align.\(align.rawValue)"
                ) {
                    model.apply { $0.arrangement.align = align }
                }
            }
        }
        .fixedSize()
    }

    private var matchSizes: some View {
        Button {
            model.apply { $0.arrangement.matchSizes.toggle() }
        } label: {
            Label("Same size", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(arrangement.matchSizes ? Theme.page : Theme.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(arrangement.matchSizes ? Theme.ink : Theme.softFill, in: Capsule())
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityAddTraits(arrangement.matchSizes ? .isSelected : [])
        .accessibilityIdentifier("layout.matchSizes")
    }

    /// Puts every screenshot a drag moved (in Backdrop) back where the arrangement has it. One undo step.
    private var resetPositions: some View {
        let hasMoved = model.document.hasMovedImages
        return Button {
            model.resetImagePositions()
        } label: {
            Label("Reset positions", systemImage: "arrow.counterclockwise")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(Theme.softFill, in: Capsule())
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(!hasMoved)
        .opacity(hasMoved ? 1 : 0.4)
        .accessibilityIdentifier("layout.resetPositions")
    }

    private func choice(
        symbol: String, title: String, isSelected: Bool, identifier: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(isSelected ? Theme.page : Theme.ink)
                .frame(width: Theme.target, height: Theme.target)
                .background(isSelected ? Theme.ink : Theme.softFill, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(.rect)
        }
        .buttonStyle(PressScaleButtonStyle())
        .motion(.snappy(duration: 0.2), value: isSelected)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

extension Arrangement.Align {
    var title: String {
        switch self {
        case .start: "Align start"
        case .center: "Align center"
        case .end: "Align end"
        }
    }

    /// A row lines its screenshots up top, middle or bottom; a column left, center or right.
    func symbol(for style: Arrangement.Style) -> String {
        switch (style, self) {
        case (.column, .start): "align.horizontal.left"
        case (.column, .center): "align.horizontal.center"
        case (.column, .end): "align.horizontal.right"
        case (_, .start): "align.vertical.top"
        case (_, .center): "align.vertical.center"
        case (_, .end): "align.vertical.bottom"
        }
    }
}
