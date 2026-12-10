import SwiftUI

/// Shott's buttons (docs/design/buttons.md). Every control is one of four: an icon button, a capsule, a tool or a
/// choice. Pictures that are tapped (tiles, swatches, thumbnails, color dots) take `PressScaleButtonStyle`.
/// A call site gives the label and the style gives the font, the ink, the ground, the size and the pressed and
/// disabled states, so no button sets these itself.
extension Theme {
    /// The symbols of buttons: one weight for actions, a lighter and larger one for the tools.
    enum Symbol {
        /// Every icon button, choice and capsule symbol.
        static let action = Font.body.weight(.semibold)
        /// A tool on the dock and an item of the hold menu.
        static let tool = Font.system(size: 20, weight: .medium)
        /// A tool on the dock at the accessibility text sizes, where its name hides.
        static let toolLarge = Font.system(size: 26, weight: .semibold)
    }

    /// The soft ground while a finger is on it.
    static let pressedFill = ink.opacity(0.14)
    /// A button that cannot be used now.
    static let disabledOpacity: Double = 0.4
}

extension View {
    /// The one pressed state: a small shrink, with no motion under Reduce Motion.
    func pressFeedback(_ isPressed: Bool) -> some View {
        scaleEffect(isPressed ? 0.96 : 1)
            .motion(.snappy(duration: 0.15), value: isPressed)
    }
}

/// A picture that is tapped: a tile, a swatch, a thumbnail, a color dot. It only shrinks under the finger.
struct PressScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.pressFeedback(configuration.isPressed)
    }
}

/// A round button with one symbol: a 44 point circle, the symbol in `Theme.Symbol.action`. `isOn` fills it ink, as
/// More is while its rows show. A destructive one draws its symbol in `Theme.danger`.
struct IconButtonStyle: ButtonStyle {
    enum Ground {
        /// On a card or in the tray: the soft ground.
        case soft
        /// On the page or over the picture: a solid card with a shadow.
        case card
        /// Inside a card that several buttons share, as Undo and Redo do.
        case clear
    }

    var ground: Ground = .soft
    var isOn = false
    var isDestructive = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .labelStyle(.iconOnly)
            .font(Theme.Symbol.action)
            .symbolRenderingMode(.monochrome)
            // Past this size the symbol would outgrow its circle.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(isOn ? Theme.page : isDestructive ? Theme.danger : Theme.ink)
            .frame(width: Theme.target, height: Theme.target)
            .background(fill(isPressed: configuration.isPressed), in: .circle)
        return Group {
            if ground == .card { label.floatingCard(Circle()) } else { label }
        }
        .contentShape(.circle)
        .opacity(isEnabled ? 1 : Theme.disabledOpacity)
        .pressFeedback(configuration.isPressed)
    }

    private func fill(isPressed: Bool) -> Color {
        if isOn { return Theme.ink }
        switch ground {
        case .soft: return isPressed ? Theme.pressedFill : Theme.softFill
        case .card, .clear: return isPressed ? Theme.softFill : .clear
        }
    }
}

/// A capsule with a word, or a symbol and a word: 44 points tall, 14 points of side padding. Ink is the one main
/// action of a card, a sheet or a mode (Done), soft is every other on a card, card is one on the page or over the
/// picture, and accent is Copy alone. `isOn` fills a soft one ink, for a chip that is picked.
struct CapsuleButtonStyle: ButtonStyle {
    enum Kind { case ink, soft, card, accent }
    enum Width {
        /// As wide as its words.
        case hug
        /// The whole row.
        case fill
        /// A circle, for a symbol alone.
        case round
    }

    var kind: Kind = .soft
    var isOn = false
    var isDestructive = false
    var width: Width = .hug
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(kind == .accent ? Theme.title(.headline) : .subheadline.weight(.semibold))
            .symbolRenderingMode(.monochrome)
            .lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, width == .round ? 0 : 14)
            .frame(
                minWidth: width == .round ? Theme.target : nil, maxWidth: width == .fill ? .infinity : nil,
                minHeight: Theme.target
            )
            .background {
                Capsule()
                    .fill(fill(isPressed: configuration.isPressed))
                    .overlay { Capsule().stroke(kind == .card ? Theme.hairline : .clear, lineWidth: 1) }
                    .shadow(color: shadow, radius: kind == .card ? 14 : 10, y: kind == .card ? 6 : 5)
            }
            .contentShape(.capsule)
            // Copy shows its progress instead of dimming.
            .opacity(isEnabled || kind == .accent ? 1 : Theme.disabledOpacity)
            .pressFeedback(configuration.isPressed)
    }

    private var foreground: Color {
        switch kind {
        case .ink: Theme.page
        case .accent: Theme.onAccent
        case .soft, .card: isOn ? Theme.page : isDestructive ? Theme.danger : Theme.ink
        }
    }

    /// The card's shadow is the one of `floatingCard`, and Copy glows in its own coral.
    private var shadow: Color {
        switch kind {
        case .card: .black.opacity(0.14)
        case .accent: Theme.accent.opacity(0.35)
        case .ink, .soft: .clear
        }
    }

    private func fill(isPressed: Bool) -> Color {
        switch kind {
        case .ink: Theme.ink.opacity(isPressed ? 0.85 : 1)
        case .accent: Theme.accent
        case .soft: isOn ? Theme.ink : isPressed ? Theme.pressedFill : Theme.softFill
        case .card: isOn ? Theme.ink : Theme.surface
        }
    }
}

/// A tool: a symbol over its name, on the dock and in the hold menu. The open one sits on an ink ground and a pressed
/// one on `pressed`, the tool's own pastel on the dock.
struct ToolButtonStyle: ButtonStyle {
    var pressed: Color = Theme.softFill
    var isOpen = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        configuration.label
            .foregroundStyle(isOpen ? Theme.page : Theme.ink)
            .background {
                if isOpen {
                    shape.fill(Theme.ink)
                } else if configuration.isPressed {
                    shape.fill(pressed)
                }
            }
            .contentShape(.rect)
            .pressFeedback(configuration.isPressed)
    }
}

/// What a tool button shows: its symbol and, where there is room, its name under it.
struct ToolLabel: View {
    let symbol: String
    var title: String?
    var isLarge = false

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: symbol)
                .font(isLarge ? Theme.Symbol.toolLarge : Theme.Symbol.tool)
                .symbolRenderingMode(.monochrome)
                .frame(height: isLarge ? 32 : 24)
            if let title {
                Text(title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .dynamicTypeSize(...DynamicTypeSize.large)
            }
        }
    }
}

/// One of a row of choices (a style, a font, an arrangement): at least 44 points each way, the picked one on an ink
/// ground with `Theme.Radius.swatch` corners. `isFilled` gives the others the soft ground, for a choice that stands
/// alone or in a row with gaps.
struct ChoiceButtonStyle: ButtonStyle {
    let isSelected: Bool
    var isFilled = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.swatch, style: .continuous)
        configuration.label
            .font(Theme.Symbol.action)
            .symbolRenderingMode(.monochrome)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(isSelected ? Theme.page : Theme.ink)
            .frame(minWidth: Theme.target, minHeight: Theme.target)
            .background(fill(isPressed: configuration.isPressed), in: shape)
            .contentShape(shape)
            .pressFeedback(configuration.isPressed)
    }

    private func fill(isPressed: Bool) -> Color {
        if isSelected { return Theme.ink }
        if isPressed { return Theme.pressedFill }
        return isFilled ? Theme.softFill : .clear
    }
}
