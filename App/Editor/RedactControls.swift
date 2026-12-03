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

/// Text or Area: what the box hides. The same control sits on the box's bar, as icons, and in the Redact panel,
/// with names.
struct RedactScopeToggle: View {
    let model: EditorModel
    let current: RedactScope
    var stretches = false
    var compact = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(RedactScope.allCases) { scope in
                let isSelected = scope == current
                Button {
                    Task { await model.chooseRedactScope(scope) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: scope.symbol)
                        if !compact { Text(scope.title) }
                    }
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(isSelected ? Theme.page : Theme.ink)
                    .padding(.horizontal, compact ? 0 : 12)
                    .frame(
                        minWidth: compact ? 36 : nil, maxWidth: stretches ? .infinity : nil, minHeight: 36
                    )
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
        .animation(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }
}

/// The four styles as pastel tiles with a sample and a name, for the Redact panel.
struct RedactStylePicker: View {
    let model: EditorModel
    let current: RedactStyle

    var body: some View {
        HStack(spacing: 8) {
            ForEach(RedactStyle.allCases) { style in
                let isSelected = style == current
                Button {
                    model.chooseRedactStyle(style)
                } label: {
                    VStack(spacing: 6) {
                        RedactStyleGlyph(style: style, color: isSelected ? Theme.page : Theme.ink)
                            .frame(height: 20)
                        Text(style.title)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? Theme.page : Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(
                        isSelected ? Theme.ink : style.pastel.color, in: .rect(cornerRadius: 18, style: .continuous)
                    )
                    .contentShape(.rect(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(style.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("redact.style.\(style.rawValue)")
            }
        }
        .animation(.snappy(duration: 0.2), value: current)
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
        }
    }

    var color: Color { Color(hex: rgb) }
}

/// The colors as a row of dots. One tap picks a color, for the picked box and for new boxes.
struct RedactTintSwatches: View {
    let model: EditorModel
    let current: RedactTint
    var size: CGFloat = 32

    var body: some View {
        HStack(spacing: 8) {
            ForEach(RedactTint.allCases, id: \.self) { tint in
                let isSelected = tint == current
                Button {
                    model.chooseRedactTint(tint)
                } label: {
                    Circle()
                        .fill(tint.color)
                        .overlay { Circle().strokeBorder(Theme.ink.opacity(0.15), lineWidth: 1) }
                        .padding(isSelected ? 4 : 0)
                        .overlay { if isSelected { Circle().strokeBorder(Theme.ink, lineWidth: 2) } }
                        .frame(width: size, height: size)
                        .frame(minWidth: 36, minHeight: 36)
                        .contentShape(.circle)
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(tint.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("redact.tint.\(tint.rawValue)")
            }
        }
        .animation(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }
}

/// The colors with their label, for the Redact panel.
struct RedactTintPicker: View {
    let model: EditorModel
    let current: RedactTint

    var body: some View {
        HStack(spacing: 10) {
            Text("Color")
                .font(.subheadline)
                .opacity(0.6)
            Spacer(minLength: 0)
            RedactTintSwatches(model: model, current: current)
        }
    }
}

/// Floats next to the picked box: what it hides, how, its color and strength, and delete. The canvas places it above
/// the box, or below it when there is no room above. A tap on the color dot opens the colors and the strength
/// right here, so the box changes without opening a panel.
struct RedactionBar: View {
    let model: EditorModel
    @State private var showsOptions = false

    var body: some View {
        let style = model.selectedRedaction?.style ?? model.redactStyle
        let scope = model.selectedRedaction.map { RedactScope($0.target) } ?? model.redactScope
        let tint = model.selectedRedaction?.tint ?? model.redactTint
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                RedactScopeToggle(model: model, current: scope, compact: true)

                ForEach(RedactStyle.allCases) { option in
                    let isSelected = option == style
                    Button {
                        model.chooseRedactStyle(option)
                    } label: {
                        RedactStyleGlyph(style: option, color: isSelected ? Theme.page : Theme.ink)
                            .frame(width: 36, height: 36)
                            .background(isSelected ? Theme.ink : option.pastel.color, in: .circle)
                            .contentShape(.circle)
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityLabel(option.title)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("redact.style.\(option.rawValue)")
                }

                optionsButton(style: style, tint: tint)

                Button {
                    model.deleteSelectedRedaction()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.red)
                        .frame(width: 36, height: 36)
                        .background(Theme.ink.opacity(0.07), in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel("Delete")
                .accessibilityIdentifier("redact.delete")
            }

            if showsOptions, style.takesTint || style.takesStrength {
                VStack(spacing: 4) {
                    if style.takesTint {
                        RedactTintSwatches(model: model, current: tint, size: 26)
                    }
                    if style.takesStrength {
                        RedactStrengthSlider(model: model, style: style, compact: true)
                            .padding(.horizontal, 8)
                    }
                }
                .frame(width: 280)
                .padding(.bottom, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(4)
        .floatingCard(RoundedRectangle(cornerRadius: 23, style: .continuous))
        .animation(.snappy(duration: 0.2), value: style)
        .animation(.snappy(duration: 0.2), value: showsOptions)
        .sensoryFeedback(.selection, trigger: style)
    }

    /// The box's color as a dot, or a slider symbol for pixelate, which has a block size but no color.
    private func optionsButton(style: RedactStyle, tint: RedactTint) -> some View {
        Button {
            showsOptions.toggle()
        } label: {
            ZStack {
                if style.takesTint {
                    Circle()
                        .fill(tint.color)
                        .overlay { Circle().strokeBorder(Theme.ink.opacity(0.2), lineWidth: 1) }
                        .frame(width: 22, height: 22)
                } else {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                }
            }
            .frame(width: 36, height: 36)
            .background(showsOptions ? Theme.ink.opacity(0.16) : Theme.ink.opacity(0.07), in: .circle)
            .contentShape(.circle)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(style.takesStrength ? (style.takesTint ? "Color and strength" : "Block size") : "Color")
        .accessibilityValue(style.takesTint ? tint.title : "")
        .accessibilityAddTraits(showsOptions ? .isSelected : [])
        .accessibilityIdentifier("redact.options")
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
                    .opacity(0.6)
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
