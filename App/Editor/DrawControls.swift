import SwiftUI

extension RedactTint {
    /// The colors a line offers first. A pen gets the arrow colors; a marker gets light highlighter colors, which
    /// leave the words under them readable.
    static func strokePresets(_ kind: StrokeKind) -> [RedactTint] {
        switch kind {
        case .pen: arrowPresets
        case .marker:
            [.custom(rgb: 0xF5CD2C), .custom(rgb: 0x7EE0A1), .custom(rgb: 0xFF9EC4), .custom(rgb: 0x8CC8FF), .coral]
        }
    }

    /// A kind's colors, with any other picked color as one more dot.
    func strokeSwatches(_ kind: StrokeKind) -> [RedactTint] {
        let presets = RedactTint.strokePresets(kind)
        return presets.contains(self) ? presets : presets + [self]
    }
}

/// One drawing tool as a small upright drawing, like the tools in a pencil case: a body with its nib on top. The
/// current one is raised and filled ink. The pen and the marker show their color at the nib.
struct DrawNib: View {
    let mode: DrawMode
    let isSelected: Bool
    let tint: Color

    var body: some View {
        Canvas { context, size in
            let stem = CGRect(x: size.width / 2 - 8, y: size.height * 0.42, width: 16, height: size.height * 0.62)
            let fill: Color = isSelected ? Theme.ink : Theme.surface
            let line: Color = Theme.ink
            let tip = tipPath(above: stem)
            context.fill(tip, with: .color(tipColor))
            context.stroke(tip, with: .color(line), lineWidth: 1.5)
            let column = Path(roundedRect: stem, cornerSize: CGSize(width: 3, height: 3))
            context.fill(column, with: .color(fill))
            context.stroke(column, with: .color(line), lineWidth: 1.5)
            if mode == .arrow {
                // An arrow printed on the body, so the mode reads without its name.
                let start = CGPoint(x: stem.midX - 4, y: stem.minY + 16)
                let end = CGPoint(x: stem.midX + 4, y: stem.minY + 6)
                let curve = ArrowGeometry.Curve(
                    start: start, through: CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2), end: end)
                if let shape = ArrowGeometry.shape(.bold, curve: curve, lineWidth: 1.6) {
                    let mark = Path(shape.path)
                    let color: Color = isSelected ? Theme.page : Theme.ink
                    context.fill(mark, with: .color(color))
                    context.stroke(mark, with: .color(color), lineWidth: shape.strokeWidth)
                }
            }
        }
        .frame(width: 34, height: 46)
        .offset(y: isSelected ? -6 : 2)
        .accessibilityHidden(true)
    }

    private var tipColor: Color {
        switch mode {
        case .pen, .marker: tint
        case .arrow: Theme.accent
        case .eraser: Theme.Pastel.blush.color
        }
    }

    /// The nib: a fine cone for the pen, a slanted chisel for the marker, a short cone for the arrow and a soft
    /// rounded block for the eraser.
    private func tipPath(above body: CGRect) -> Path {
        var path = Path()
        let top = body.minY
        switch mode {
        case .pen:
            path.move(to: CGPoint(x: body.minX + 1, y: top + 1))
            path.addLine(to: CGPoint(x: body.midX - 1, y: top - 15))
            path.addLine(to: CGPoint(x: body.midX + 1, y: top - 15))
            path.addLine(to: CGPoint(x: body.maxX - 1, y: top + 1))
            path.closeSubpath()
        case .marker:
            path.move(to: CGPoint(x: body.minX + 1, y: top + 1))
            path.addLine(to: CGPoint(x: body.minX + 3, y: top - 10))
            path.addLine(to: CGPoint(x: body.maxX - 3, y: top - 15))
            path.addLine(to: CGPoint(x: body.maxX - 1, y: top + 1))
            path.closeSubpath()
        case .arrow:
            path.move(to: CGPoint(x: body.minX + 1, y: top + 1))
            path.addLine(to: CGPoint(x: body.midX, y: top - 12))
            path.addLine(to: CGPoint(x: body.maxX - 1, y: top + 1))
            path.closeSubpath()
        case .eraser:
            path.addRoundedRect(
                in: CGRect(x: body.minX, y: top - 12, width: body.width, height: 14),
                cornerSize: CGSize(width: 5, height: 5))
        }
        return path
    }
}

/// The four drawing tools as a row of nibs, like the tool row of iOS Markup, with the current one raised. A tap
/// switches what a drag on the image does.
struct DrawModeRow: View {
    let model: EditorModel

    var body: some View {
        HStack(spacing: 2) {
            ForEach(DrawMode.allCases) { mode in
                let isSelected = mode == model.drawMode
                Button {
                    model.chooseDrawMode(mode)
                } label: {
                    DrawNib(mode: mode, isSelected: isSelected, tint: tint(for: mode))
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .bottom)
                        .contentShape(.rect)
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("draw.mode.\(mode.rawValue)")
            }
        }
        .frame(height: 52)
        // The nibs rise out of the bottom edge, as tools out of a tray.
        .clipped()
        .overlay(alignment: .bottom) {
            Capsule().fill(Theme.hairline).frame(height: 1.5)
        }
        .motion(.snappy(duration: 0.2), value: model.drawMode)
        .sensoryFeedback(.selection, trigger: model.drawMode)
    }

    private func tint(for mode: DrawMode) -> Color {
        guard let kind = mode.strokeKind else { return Theme.ink }
        if model.selectedStroke?.kind == kind { return model.activeStroke.tint.color }
        return (model.strokeTints[kind] ?? .coral).color
    }
}

/// Thin to thick, with a thin and a thick mark at its ends, so it needs no words. A drag on a picked line is one undo
/// step.
struct StrokeWidthSlider: View {
    let model: EditorModel

    private var width: Binding<Double> {
        Binding(
            get: { model.activeStroke.width },
            set: { model.chooseStrokeWidth($0) }
        )
    }

    var body: some View {
        HStack(spacing: 10) {
            mark(height: 2)
            Slider(
                value: width, in: 0...1,
                onEditingChanged: { editing in
                    guard model.selectedStroke != nil else { return }
                    if editing { model.beginGesture() } else { model.endGesture() }
                }
            )
            .accessibilityLabel("Line width")
            .accessibilityIdentifier("stroke.width")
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
}

/// How a line looks, all inline, for the line's bar and the Draw panel alike: the colors and the width. A hold on a
/// color swaps these for the fuller set of colors until one is picked or Fewer colors is tapped. The bar passes
/// `onDelete`, which puts Delete after the colors.
struct StrokeStyleOptions: View {
    let model: EditorModel
    @Binding var showsColors: Bool
    var onDelete: (() -> Void)?

    var body: some View {
        let (kind, tint, _) = model.activeStroke
        VStack(spacing: 2) {
            if showsColors {
                RedactColorGrid(current: tint, prefix: "stroke") { picked in
                    model.chooseStrokeTint(picked)
                    showsColors = false
                }
                PanelPillButton(title: "Fewer colors") { showsColors = false }
                    .accessibilityIdentifier("stroke.fewerColors")
            } else {
                HStack(spacing: 4) {
                    RedactTintSwatches(
                        swatches: tint.strokeSwatches(kind), current: tint, prefix: "stroke",
                        pick: { model.chooseStrokeTint($0) }, onMore: { showsColors = true })
                    if let onDelete { BarDeleteButton(identifier: "stroke.delete", action: onDelete) }
                }
                StrokeWidthSlider(model: model)
                    .padding(.horizontal, 8)
            }
        }
        .motion(.snappy(duration: 0.2), value: showsColors)
    }
}

/// Floats next to the picked line, with everything inline: the colors and Delete, then the width. The canvas places
/// it as it places an arrow's bar.
struct StrokeBar: View {
    let model: EditorModel
    @State private var showsColors = false

    private static let gridColumns = 8

    var body: some View {
        let (kind, tint, _) = model.activeStroke
        let columns = showsColors ? Self.gridColumns : tint.strokeSwatches(kind).count + 1
        StrokeStyleOptions(model: model, showsColors: $showsColors) { model.deleteSelectedStroke() }
            .frame(width: CGFloat(columns) * Theme.target)
            .padding(4)
            .floatingCard(RoundedRectangle(cornerRadius: 23, style: .continuous))
            .motion(.snappy(duration: 0.2), value: columns)
    }
}
