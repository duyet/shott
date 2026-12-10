import SwiftUI

extension ArrowStyle: Identifiable {
    var id: String { rawValue }

    var title: String {
        switch self {
        case .bold: "Bold"
        case .outline: "Outline"
        case .line: "Line"
        case .double: "Two heads"
        }
    }
}

extension RedactTint {
    /// The colors an arrow offers first: the accent, a marker yellow, blue, black and white.
    static let arrowPresets: [RedactTint] = [.coral, .custom(rgb: 0xF5CD2C), .blue, .ink, .white]

    /// The arrow colors, with any other picked color as one more dot.
    var arrowSwatches: [RedactTint] {
        RedactTint.arrowPresets.contains(self) ? RedactTint.arrowPresets : RedactTint.arrowPresets + [self]
    }

    /// The edge colors an arrow offers after Auto: white, black, the accent and yellow. Four keep the edge row, with
    /// Auto, a custom color and More colors, within seven 44 point targets.
    static let arrowEdgePresets: [RedactTint] = [.custom(rgb: 0xFFFFFF), .ink, .coral, .custom(rgb: 0xF5CD2C)]

    /// The edge colors, with any other picked edge as one more dot.
    static func arrowEdgeSwatches(_ edge: RedactTint?) -> [RedactTint] {
        guard let edge, !arrowEdgePresets.contains(edge) else { return arrowEdgePresets }
        return arrowEdgePresets + [edge]
    }
}

/// A small arrow in one color, built by `ArrowGeometry`, so a style button shows the shape the picture gets.
/// `progress` below 1 stops the arrow short, for the demo that draws it.
struct ArrowGlyph: View {
    let style: ArrowStyle
    let color: Color
    var canvas = CGSize(width: 30, height: 22)
    var progress: CGFloat = 1

    var body: some View {
        Canvas { context, size in
            let start = CGPoint(x: size.width * 0.12, y: size.height * 0.84)
            let reach = CGSize(width: size.width * 0.76 * progress, height: size.height * 0.68 * progress)
            let end = CGPoint(x: start.x + reach.width, y: start.y - reach.height)
            let middle = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
            let curve = ArrowGeometry.Curve(start: start, through: middle, end: end)
            guard let shape = ArrowGeometry.shape(style, curve: curve, lineWidth: size.height * 0.11) else { return }
            let path = Path(shape.path)
            let stroke = StrokeStyle(lineWidth: max(shape.strokeWidth, 1.4), lineCap: .round, lineJoin: .round)
            if style == .bold { context.fill(path, with: .color(color)) }
            context.stroke(path, with: .color(color), style: stroke)
        }
        .frame(width: canvas.width, height: canvas.height)
        .accessibilityHidden(true)
    }
}

/// The four styles as one row of small buttons, each a drawing of its arrow. The current one is filled ink. A tap
/// applies a style to the picked arrow, and to new arrows after it.
struct ArrowStyleRow: View {
    let model: EditorModel
    let current: ArrowStyle

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ArrowStyle.allCases) { style in
                let isSelected = style == current
                Button {
                    model.chooseArrowStyle(style)
                } label: {
                    ArrowGlyph(style: style, color: isSelected ? Theme.page : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: Theme.target)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.ink)
                            }
                        }
                        .contentShape(.rect(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(style.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("arrow.style.\(style.rawValue)")
            }
        }
        .motion(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }
}

/// Thin to thick, with a thin and a thick mark at its ends, so it needs no words. A drag on a picked arrow is one
/// undo step, the same way a backdrop slider is.
struct ArrowWidthSlider: View {
    let model: EditorModel

    private var width: Binding<Double> {
        Binding(
            get: { model.activeArrow.width },
            set: { model.chooseArrowWidth($0) }
        )
    }

    var body: some View {
        HStack(spacing: 10) {
            mark(height: 2)
            slider
            mark(height: 8)
        }
        .frame(minHeight: 32)
        .sensoryFeedback(.selection, trigger: Int((width.wrappedValue * 4).rounded()))
    }

    private func mark(height: CGFloat) -> some View {
        Capsule()
            .fill(Theme.ink)
            .frame(width: 16, height: height)
            .accessibilityHidden(true)
    }

    private var slider: some View {
        Slider(
            value: width, in: 0...1,
            onEditingChanged: { editing in
                guard model.selectedArrow != nil else { return }
                if editing { model.beginGesture() } else { model.endGesture() }
            }
        )
        .accessibilityLabel("Arrow width")
        .accessibilityIdentifier("arrow.width")
    }
}

/// A round Delete, or Remove, in the dock's tray.
struct BarDeleteButton: View {
    let identifier: String
    var label = "Delete"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "trash")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.danger)
                .frame(width: Theme.target, height: Theme.target)
                .background(Theme.softFill, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

/// The edge under an arrow's color: Auto, which picks white or ink to contrast with the color, then the edge colors
/// and More colors. A tap on a color sets the picked arrow's edge, and new arrows' after it.
struct ArrowEdgeRow: View {
    let model: EditorModel
    let current: RedactTint?
    let onMore: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let swatches = RedactTint.arrowEdgeSwatches(current)
        HStack(spacing: 0) {
            autoButton
            // Auto and five more targets fit the tray, so a custom edge takes the More colors dot's place.
            RedactTintSwatches(
                swatches: swatches, current: current, prefix: "arrow.edge",
                pick: { model.chooseArrowEdge($0) }, onMore: onMore, showsMore: swatches.count < 5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Edge")
    }

    /// One target wide: "Edge" over "Auto", filled ink while the edge is automatic.
    private var autoButton: some View {
        let isSelected = current == nil
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button {
            model.chooseArrowEdge(nil)
        } label: {
            VStack(spacing: 0) {
                if !typeSize.isAccessibilitySize {
                    Text("Edge")
                        .font(.caption2.weight(.semibold))
                        .opacity(Theme.mutedOpacity)
                }
                Text("Auto")
                    .font(.caption.weight(.bold))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(isSelected ? Theme.page : Theme.ink)
            .frame(width: Theme.target, height: Theme.target)
            .background(isSelected ? Theme.ink : Theme.softFill, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel("Automatic edge")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("arrow.edge.auto")
    }
}

/// How an arrow looks, as the rows of the dock's tray: the four styles, then the colors. `showsMore` gives the rows
/// behind the tray's More: the edge and the width. A hold on a color, or the More colors dot, swaps the rows for the
/// fuller set of colors, for the arrow or for its edge, until one is picked or Fewer colors is tapped.
struct ArrowStyleOptions: View {
    let model: EditorModel
    @Binding var showsColors: Bool
    var showsMore = false
    /// Whether the fuller set of colors picks the edge rather than the arrow's color.
    @State private var picksEdge = false

    var body: some View {
        let (style, tint, _) = model.activeArrow
        let edge = model.activeArrowEdge
        let gridCurrent: RedactTint? = picksEdge ? edge : Optional(tint)
        if showsColors {
            RedactColorGrid(current: gridCurrent, prefix: picksEdge ? "arrow.edge" : "arrow") { picked in
                if picksEdge { model.chooseArrowEdge(picked) } else { model.chooseArrowTint(picked) }
                showsColors = false
            }
            PanelPillButton(title: "Fewer colors") { showsColors = false }
                .accessibilityIdentifier("arrow.fewerColors")
        } else if showsMore {
            ArrowEdgeRow(model: model, current: edge) {
                picksEdge = true
                showsColors = true
            }
            ArrowWidthSlider(model: model)
                .padding(.horizontal, 8)
                .frame(minHeight: Theme.target)
        } else {
            ArrowStyleRow(model: model, current: style)
            RedactTintSwatches(
                swatches: tint.arrowSwatches, current: tint, prefix: "arrow",
                pick: { model.chooseArrowTint($0) },
                onMore: {
                    picksEdge = false
                    showsColors = true
                }, showsMore: tint.arrowSwatches.count < 6)
        }
    }
}
