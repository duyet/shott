import SwiftUI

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
        case .erase:
            Image(systemName: "eraser.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
        }
    }
}

/// Text or Area: what the box hides. The same control sits on the box's bar and in the Redact panel.
struct RedactScopeToggle: View {
    let model: EditorModel
    let current: RedactScope
    var stretches = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(RedactScope.allCases) { scope in
                let isSelected = scope == current
                Button {
                    Task { await model.chooseRedactScope(scope) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: scope.symbol)
                        Text(scope.title)
                    }
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(isSelected ? Theme.page : Theme.ink)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: stretches ? .infinity : nil, minHeight: 36)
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

/// The three styles as pastel tiles with a sample and a name, for the Redact panel.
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

    var next: RedactTint {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

/// The bar colors for blurred text, as a row of dots, for the Redact panel.
struct RedactTintPicker: View {
    let model: EditorModel
    let current: RedactTint

    var body: some View {
        HStack(spacing: 10) {
            Text("Color")
                .font(.subheadline)
                .opacity(0.6)
            Spacer(minLength: 0)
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
                        .frame(width: 32, height: 32)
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

/// Floats next to the picked box: what it hides, how, and delete. The canvas places it above the box, or below it
/// when there is no room above.
struct RedactionBar: View {
    let model: EditorModel

    var body: some View {
        let style = model.selectedRedaction?.style ?? model.redactStyle
        let scope = model.selectedRedaction.map { RedactScope($0.target) } ?? model.redactScope
        let tint = model.selectedRedaction?.tint ?? model.redactTint
        HStack(spacing: 4) {
            RedactScopeToggle(model: model, current: scope)

            HStack(spacing: 4) {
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
            }

            // Blur and erase take a wash. One tap moves to the next color. Pixelate has no color.
            if style != .pixelate {
                Button {
                    model.chooseRedactTint(tint.next)
                } label: {
                    Circle()
                        .fill(tint.color)
                        .overlay { Circle().strokeBorder(Theme.ink.opacity(0.2), lineWidth: 1) }
                        .frame(width: 24, height: 24)
                        .frame(width: 36, height: 36)
                        .background(Theme.ink.opacity(0.07), in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel("Color")
                .accessibilityValue(tint.title)
                .accessibilityHint("Switches to the next color")
                .accessibilityIdentifier("redact.tint")
            }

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
        .padding(4)
        .floatingCard(Capsule())
        .animation(.snappy(duration: 0.2), value: style)
        .sensoryFeedback(.selection, trigger: style)
    }
}

/// Soft to strong. A drag on a selected box is one undo step, the same way a backdrop slider is.
struct RedactStrengthSlider: View {
    let model: EditorModel

    private var strength: Binding<Double> {
        Binding(
            get: { model.selectedRedaction?.strength ?? model.redactStrength },
            set: { model.chooseRedactStrength($0) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Soft")
                Spacer(minLength: 4)
                Text("Strong")
            }
            .font(.caption.weight(.semibold))
            .opacity(0.6)
            Slider(
                value: strength, in: 0...1,
                onEditingChanged: { editing in
                    guard model.selectedRedaction != nil else { return }
                    if editing { model.beginGesture() } else { model.endGesture() }
                }
            )
            .accessibilityLabel("Blur strength")
            .accessibilityIdentifier("redact.strength")
        }
        .sensoryFeedback(.selection, trigger: Int((strength.wrappedValue * 4).rounded()))
    }
}
