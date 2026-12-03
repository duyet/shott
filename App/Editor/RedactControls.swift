import SwiftUI

extension RedactStyle {
    /// Blur, redact and erase take a color. Pixelate keeps the colors it averages.
    var takesTint: Bool { self != .pixelate }
    /// Blur has a strength and pixelate a block size. Redact and erase leave nothing to tune.
    var takesStrength: Bool { self == .blur || self == .pixelate }
}

/// A tiny sample of what each style does to a word, so the choice reads at a glance.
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

/// Text or Area: what the box hides. The same control sits on the box's bar, as names only, and in the Redact panel,
/// with a symbol beside each name.
struct RedactScopeToggle: View {
    let model: EditorModel
    let current: RedactScope
    var stretches = false
    var titlesOnly = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(RedactScope.allCases) { scope in
                let isSelected = scope == current
                Button {
                    Task { await model.chooseRedactScope(scope) }
                } label: {
                    HStack(spacing: 5) {
                        if !titlesOnly { Image(systemName: scope.symbol) }
                        Text(scope.title)
                    }
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(isSelected ? Theme.page : Theme.ink)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: stretches ? .infinity : nil, minHeight: Theme.target)
                    .background {
                        if isSelected { Capsule().fill(Theme.ink) }
                    }
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .disabled(model.pendingSelection != nil)
                .accessibilityLabel("Hide \(scope.title.lowercased())")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("redact.scope.\(scope.rawValue)")
            }
        }
        .padding(3)
        .background(Theme.Pastel.blush.color, in: .capsule)
        .motion(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }
}

/// The four styles as pastel tiles with a sample and a name, for the Redact panel and, smaller, for the options of
/// the box's bar.
struct RedactStylePicker: View {
    let model: EditorModel
    let current: RedactStyle
    var compact = false

    var body: some View {
        let corner: CGFloat = compact ? 14 : 18
        HStack(spacing: compact ? 4 : 8) {
            ForEach(RedactStyle.allCases) { style in
                let isSelected = style == current
                Button {
                    model.chooseRedactStyle(style)
                } label: {
                    VStack(spacing: compact ? 2 : 6) {
                        RedactStyleGlyph(style: style, color: isSelected ? Theme.page : Theme.ink)
                            .frame(height: 20)
                        Text(style.title)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? Theme.page : Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: compact ? 48 : 64)
                    .background(
                        isSelected ? Theme.ink : style.pastel.color,
                        in: .rect(cornerRadius: corner, style: .continuous)
                    )
                    .contentShape(.rect(cornerRadius: corner, style: .continuous))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(style.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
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
}

/// One color as a dot, with a ring when it is the picked one. The dot sits in a 44 point target.
struct RedactColorDot: View {
    let color: Color
    let isSelected: Bool
    var size: CGFloat = 32

    var body: some View {
        Circle()
            .fill(color)
            .overlay { Circle().strokeBorder(Theme.ink.opacity(0.15), lineWidth: 1) }
            .padding(isSelected ? 4 : 0)
            .overlay { if isSelected { Circle().strokeBorder(Theme.ink, lineWidth: 2) } }
            .frame(width: size, height: size)
            .frame(minWidth: Theme.target, minHeight: Theme.target)
            .contentShape(.circle)
    }
}

/// The colors as a row of dots. One tap picks a color, for the picked box and for new boxes. A custom color shows as
/// one more dot while it is the picked one. With `onMore`, a hold on any dot opens the fuller set of colors, and a
/// last dot does the same with a tap.
struct RedactTintSwatches: View {
    let model: EditorModel
    let current: RedactTint
    var size: CGFloat = 32
    var onMore: (() -> Void)?

    private var tints: [RedactTint] {
        if case .custom = current { RedactTint.presets + [current] } else { RedactTint.presets }
    }

    var body: some View {
        HStack(spacing: onMore == nil ? 8 : 4) {
            ForEach(tints, id: \.self) { tint in
                let isSelected = tint == current
                RedactColorDot(color: tint.color, isSelected: isSelected, size: size)
                    .gesture(hold.exclusively(before: TapGesture().onEnded { model.chooseRedactTint(tint) }))
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityLabel(tint.title)
                    .accessibilityAction { model.chooseRedactTint(tint) }
                    .accessibilityAction(named: "More colors") { onMore?() }
                    .accessibilityIdentifier("redact.tint.\(tint.storage)")
            }
            if let onMore {
                Button(action: onMore) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: size, height: size)
                        .background(Theme.ink.opacity(0.07), in: .circle)
                        .frame(minWidth: Theme.target, minHeight: Theme.target)
                        .contentShape(.circle)
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel("More colors")
                .accessibilityIdentifier("redact.tint.more")
            }
        }
        .motion(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }

    /// A hold opens the fuller set of colors. Where there is none to open, a hold does nothing.
    private var hold: some Gesture {
        LongPressGesture(minimumDuration: 0.45).onEnded { _ in onMore?() }
    }
}

/// The colors with their label, for the Redact panel. With `onMore`, a hold on a color or the last dot opens the
/// fuller set of colors.
struct RedactTintPicker: View {
    let model: EditorModel
    let current: RedactTint
    var onMore: (() -> Void)?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                label
                Spacer(minLength: 0)
                RedactTintSwatches(model: model, current: current, onMore: onMore)
            }
            VStack(alignment: .leading, spacing: 4) {
                label
                RedactTintSwatches(model: model, current: current, onMore: onMore)
            }
        }
    }

    private var label: some View {
        Text("Color")
            .font(.subheadline)
            .opacity(Theme.mutedOpacity)
            .fixedSize()
    }
}

/// Floats next to the picked box. Text or Area, what the box hides, is the main switch. One button beside it shows
/// how the box hides (its style and color) and opens the options right here: the four styles, the colors and the
/// strength. A hold on that button, or on a color, opens the fuller set of colors. Then comes Delete. The canvas
/// places the bar above the box, or below it when there is no room above.
struct RedactionBar: View {
    let model: EditorModel
    @State private var expansion: Expansion?

    private enum Expansion {
        case options, colors
    }

    /// As wide as the fuller set of colors: eight 44 point targets.
    private static let optionsWidth: CGFloat = 8 * Theme.target

    var body: some View {
        let style = model.selectedRedaction?.style ?? model.redactStyle
        let scope = model.selectedRedaction.map { RedactScope($0.target) } ?? model.redactScope
        let tint = model.selectedRedaction?.tint ?? model.redactTint
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                RedactScopeToggle(model: model, current: scope, titlesOnly: true)

                optionsButton(style: style, tint: tint)

                Button {
                    model.deleteSelectedRedaction()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.danger)
                        .frame(width: Theme.target, height: Theme.target)
                        .background(Theme.ink.opacity(0.07), in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel("Delete")
                .accessibilityIdentifier("redact.delete")
            }

            if expansion == .colors, style.takesTint {
                RedactColorGrid(model: model, current: tint)
                    .padding(.bottom, 4)
                    .motionTransition(.opacity.combined(with: .move(edge: .top)))
            } else if expansion != nil {
                VStack(spacing: 6) {
                    RedactStylePicker(model: model, current: style, compact: true)
                    if style.takesTint {
                        RedactTintSwatches(model: model, current: tint, size: 26) { expansion = .colors }
                    }
                    if style.takesStrength {
                        RedactStrengthSlider(model: model, style: style, compact: true)
                            .padding(.horizontal, 8)
                    }
                }
                .frame(width: Self.optionsWidth)
                .padding(.bottom, 4)
                .motionTransition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(4)
        .floatingCard(RoundedRectangle(cornerRadius: 23, style: .continuous))
        .motion(.snappy(duration: 0.2), value: style)
        .motion(.snappy(duration: 0.2), value: expansion)
        .sensoryFeedback(.selection, trigger: style)
    }

    /// How the box hides: the style's sample and, for a style that takes one, its color. A tap opens or closes the
    /// options. A hold goes straight to the fuller set of colors.
    private func optionsButton(style: RedactStyle, tint: RedactTint) -> some View {
        let isOpen = expansion != nil
        return HStack(spacing: 5) {
            RedactStyleGlyph(style: style, color: Theme.ink)
                .frame(width: 24, height: 20)
            if style.takesTint {
                Circle()
                    .fill(tint.color)
                    .overlay { Circle().strokeBorder(Theme.ink.opacity(0.2), lineWidth: 1) }
                    .frame(width: 16, height: 16)
            }
            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.ink.opacity(0.5))
                .rotationEffect(.degrees(isOpen ? 180 : 0))
        }
        .padding(.horizontal, 10)
        .frame(minHeight: Theme.target)
        .background(style.pastel.color, in: .capsule)
        .contentShape(.capsule)
        .gesture(
            LongPressGesture(minimumDuration: 0.45)
                .onEnded { _ in showMoreColors(for: style) }
                .exclusively(before: TapGesture().onEnded { toggleOptions() })
        )
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(isOpen ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(style.takesTint ? "Style and color" : "Style")
        .accessibilityValue(style.takesTint ? "\(style.title), \(tint.title)" : style.title)
        .accessibilityAction { toggleOptions() }
        .accessibilityAction(named: "More colors") { showMoreColors(for: style) }
        .accessibilityIdentifier("redact.options")
    }

    private func toggleOptions() {
        expansion = expansion == nil ? .options : nil
    }

    /// Pixelate keeps the colors it averages, so it has no colors to open: the hold opens its options instead.
    private func showMoreColors(for style: RedactStyle) {
        expansion = style.takesTint ? .colors : .options
    }
}

/// Soft to strong for a blur, fine to coarse for pixelate. A drag on a selected box is one undo step, the same way a
/// backdrop slider is.
struct RedactStrengthSlider: View {
    let model: EditorModel
    let style: RedactStyle
    var compact = false

    private var strength: Binding<Double> {
        Binding(
            get: { model.selectedRedaction?.strength ?? model.redactStrength },
            set: { model.chooseRedactStrength($0) }
        )
    }

    private var ends: (low: String, high: String) {
        style == .pixelate ? ("Fine", "Coarse") : ("Soft", "Strong")
    }

    var body: some View {
        Group {
            if compact {
                HStack(spacing: 8) {
                    Text(ends.low)
                    slider
                    Text(ends.high)
                }
                .font(.caption2.weight(.semibold))
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(ends.low)
                        Spacer(minLength: 4)
                        Text(ends.high)
                    }
                    .font(.caption.weight(.semibold))
                    .opacity(Theme.mutedOpacity)
                    slider
                }
            }
        }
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
