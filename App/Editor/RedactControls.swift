import SwiftUI

extension RedactStyle {
    var takesTint: Bool { self != .pixelate }
    var takesStrength: Bool { self == .blur || self == .pixelate }
    /// The tint that lays no wash under this style. An erase with Gray is the ground around the box and nothing
    /// more, so its dot is drawn clear and named None. The other styles keep the Gray dot.
    var clearTint: RedactTint? { self == .erase ? .gray : nil }
}

struct RedactStyleGlyph: View {
    let style: RedactStyle
    let color: Color

    var body: some View {
        switch style {
        case .blur:
            Text(verbatim: "Aa")
                .font(.system(size: 16, weight: .black, design: .rounded))
                .foregroundStyle(color)
                .blur(radius: 1.6)
        case .pixelate:
            Canvas { context, size in
                let shades: [Double] = [0.95, 0.35, 0.75, 0.2, 0.5, 0.9, 0.3, 0.7, 0.25, 0.6, 0.95, 0.45]
                let cell = size.width / 4
                for (index, shade) in shades.enumerated() {
                    let rect = CGRect(
                        x: CGFloat(index % 4) * cell, y: CGFloat(index / 4) * cell, width: cell, height: cell)
                    context.fill(Path(rect), with: .color(color.opacity(shade)))
                }
            }
            .frame(width: 20, height: 15)
        case .solid:
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(color)
                .frame(width: 20, height: 9)
        case .erase:
            Image(systemName: "eraser.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
        }
    }
}

/// Both scopes in one capsule, the picked one on ink. Each cell hugs what it shows, so a name is never cut short.
private struct RedactScopeLabel: View {
    enum Parts { case both, names, symbols }

    let current: RedactScope
    let parts: Parts

    var body: some View {
        HStack(spacing: 2) {
            cell(.text)
            cell(.area)
        }
        .padding(3)
        .background(Theme.softFill, in: .capsule)
    }

    private func cell(_ scope: RedactScope) -> some View {
        let isSelected = scope == current
        return HStack(spacing: 5) {
            if parts != .names { Image(systemName: scope.symbol) }
            if parts != .symbols { Text(scope.title) }
        }
        .font(.footnote.weight(.bold))
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(isSelected ? Theme.page : Theme.ink)
        .padding(.horizontal, 8)
        .frame(minWidth: Theme.target - 6, minHeight: Theme.target - 6)
        .background {
            if isSelected { Capsule().fill(Theme.ink) }
        }
    }
}

struct RedactScopeToggle: View {
    let model: EditorModel
    let current: RedactScope

    private var other: RedactScope { current == .text ? .area : .text }

    var body: some View {
        Button {
            Task { await model.chooseRedactScope(other) }
        } label: {
            // The widest that fits the room: the symbols with the names, the names, then the symbols alone.
            ViewThatFits(in: .horizontal) {
                RedactScopeLabel(current: current, parts: .both)
                RedactScopeLabel(current: current, parts: .names)
                RedactScopeLabel(current: current, parts: .symbols)
            }
            .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        // Past this size the symbols would outgrow the row.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .disabled(model.pendingSelection != nil)
        .accessibilityLabel("Hide")
        .accessibilityValue(current.title)
        .accessibilityHint("Switches to \(other.title.lowercased())")
        .accessibilityIdentifier("redact.scope")
        .motion(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }
}

struct RedactStyleRow: View {
    let model: EditorModel
    let current: RedactStyle

    var body: some View {
        HStack(spacing: 2) {
            ForEach(RedactStyle.allCases) { style in
                let isSelected = style == current
                Button {
                    model.chooseRedactStyle(style)
                } label: {
                    RedactStyleGlyph(style: style, color: isSelected ? Theme.page : Theme.ink)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(ChoiceButtonStyle(isSelected: isSelected))
                .accessibilityLabel(style.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityHint(isSelected && style.takesStrength ? "Tap again to change the strength" : "")
                .accessibilityIdentifier("redact.style.\(style.rawValue)")
            }
        }
        .motion(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }
}

extension RedactTint {
    var title: String {
        switch self {
        case .gray: "Gray"
        case .ink: "Black"
        case .white: "White"
        case .coral: "Coral"
        case .blue: "Blue"
        case .custom: RedactPalette.name(of: rgb) ?? "Custom"
        }
    }

    var color: Color { Color(hex: rgb) }

    var swatches: [RedactTint] {
        if case .custom = self { RedactTint.presets + [self] } else { RedactTint.presets }
    }
}

struct RedactColorDot: View {
    let color: Color
    let isSelected: Bool
    var size: CGFloat = 32
    var isClear = false

    var body: some View {
        Circle()
            .fill(isClear ? Color.clear : color)
            .overlay { Circle().strokeBorder(Theme.ink.opacity(isClear ? 1 : 0.15), lineWidth: isClear ? 1.5 : 1) }
            .overlay { if isClear { ClearSlash().stroke(Theme.ink, lineWidth: 1.5) } }
            .padding(isSelected ? 4 : 0)
            .overlay { if isSelected { Circle().strokeBorder(Theme.ink, lineWidth: 2) } }
            .frame(width: size, height: size)
            .frame(minWidth: Theme.target, minHeight: Theme.target)
            .contentShape(.circle)
    }
}

private struct ClearSlash: Shape {
    func path(in rect: CGRect) -> Path {
        let reach = min(rect.width, rect.height) / 2 * 0.7071
        var path = Path()
        path.move(to: CGPoint(x: rect.midX - reach, y: rect.midY + reach))
        path.addLine(to: CGPoint(x: rect.midX + reach, y: rect.midY - reach))
        return path
    }
}

struct MoreColorsDot: View {
    var size: CGFloat = 32

    private static let rgbs: [UInt32] = [
        0xF52C2C, 0xF5CD2C, 0x2CF55E, 0x2CF5E4, 0x2C80F5, 0x902CF5, 0xF52C90, 0xF52C2C,
    ]
    private static let hues = rgbs.map { Color(hex: $0) }

    var body: some View {
        Circle()
            .strokeBorder(AngularGradient(colors: Self.hues, center: .center), lineWidth: size * 0.2)
            .overlay {
                Image(systemName: "plus")
                    .font(.system(size: size * 0.4, weight: .bold))
                    .foregroundStyle(Theme.ink)
            }
            .frame(width: size, height: size)
            .frame(minWidth: Theme.target, minHeight: Theme.target)
            .contentShape(.circle)
    }
}

struct RedactTintSwatches: View {
    let swatches: [RedactTint]
    let current: RedactTint?
    var prefix = "redact"
    let pick: (RedactTint) -> Void
    var onMore: (() -> Void)?
    var clear: RedactTint?
    var showsMore = true

    var body: some View {
        HStack(spacing: 0) {
            ForEach(swatches, id: \.self) { tint in
                let isSelected = tint == current
                RedactColorDot(color: tint.color, isSelected: isSelected, size: 28, isClear: tint == clear)
                    .frame(maxWidth: .infinity)
                    .gesture(hold.exclusively(before: TapGesture().onEnded { pick(tint) }))
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityLabel(tint == clear ? "None" : tint.title)
                    .accessibilityAction { pick(tint) }
                    .accessibilityAction(named: "More colors") { onMore?() }
                    .accessibilityIdentifier("\(prefix).tint.\(tint.storage)")
            }
            if let onMore, showsMore {
                Button(action: onMore) {
                    MoreColorsDot(size: 28)
                }
                .buttonStyle(PressScaleButtonStyle())
                .frame(maxWidth: .infinity)
                .accessibilityLabel("More colors")
                .accessibilityIdentifier("\(prefix).moreColors")
            }
        }
        .motion(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }

    private var hold: some Gesture {
        LongPressGesture(minimumDuration: 0.45).onEnded { _ in onMore?() }
    }
}

struct RedactStyleOptions: View {
    let model: EditorModel
    let style: RedactStyle
    let scope: RedactScope
    let tint: RedactTint
    @Binding var showsColors: Bool
    var showsMore = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if showsColors, style.takesTint {
            RedactColorGrid(current: tint) { picked in
                model.chooseRedactTint(picked)
                showsColors = false
            }
            PanelPillButton(title: "Fewer colors") { showsColors = false }
                .accessibilityIdentifier("redact.fewerColors")
        } else if showsMore {
            if style.takesTint, style.takesStrength { strength }
        } else {
            if typeSize.isAccessibilitySize {
                RedactScopeToggle(model: model, current: scope)
                RedactStyleRow(model: model, current: style)
            } else {
                HStack(spacing: 4) {
                    // The switch is offered what the four styles can spare, and shows what fits in it.
                    RedactScopeToggle(model: model, current: scope)
                        .layoutPriority(1)
                    RedactStyleRow(model: model, current: style)
                }
            }
            if style.takesTint {
                // Six targets fit beside the tray's buttons, so a custom color takes the More colors dot's place.
                RedactTintSwatches(
                    swatches: tint.swatches, current: tint, pick: { model.chooseRedactTint($0) },
                    onMore: { showsColors = true }, clear: style.clearTint, showsMore: tint.swatches.count < 6)
            } else if style.takesStrength {
                strength
            }
        }
    }

    private var strength: some View {
        RedactStrengthSlider(model: model, style: style)
            .padding(.horizontal, 8)
            .frame(minHeight: Theme.target)
    }
}

struct RedactStrengthSlider: View {
    let model: EditorModel
    let style: RedactStyle
    @Environment(\.dynamicTypeSize) private var typeSize

    private var strength: Binding<Double> {
        Binding(
            get: { model.activeRedact.strength },
            set: { model.chooseRedactStrength($0) }
        )
    }

    private var ends: (low: String, high: String) {
        style == .pixelate ? ("Fine", "Coarse") : ("Soft", "Strong")
    }

    var body: some View {
        HStack(spacing: 8) {
            if !typeSize.isAccessibilitySize { Text(ends.low) }
            slider
            if !typeSize.isAccessibilitySize { Text(ends.high) }
        }
        .font(.caption2.weight(.semibold))
        .frame(minHeight: 32)
        .sensoryFeedback(.selection, trigger: Int((strength.wrappedValue * 4).rounded()))
    }

    private var slider: some View {
        Slider(
            value: strength, in: 0...1,
            onEditingChanged: { editing in
                guard model.selectedRedaction != nil else { return }
                if editing { model.beginGesture() } else { model.endGesture() }
            }
        )
        .accessibilityLabel(style == .pixelate ? "Block size" : "Blur strength")
        .accessibilityIdentifier("redact.strength")
    }
}
