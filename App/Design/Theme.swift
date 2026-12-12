import SwiftUI
import UIKit

/// Shott's one look: pastel cards on a warm page, near-black ink, and a single coral accent, with a soft peach of it
/// under Copy and Paste.
/// Every screen, the editor included, follows the system appearance. In dark the page is the same paper in low light,
/// a warm cocoa, never near-black.
enum Theme {
    static let page = Color(light: 0xF3E9E4, dark: 0x2A2523)
    static let ink = Color(light: 0x141416, dark: 0xF6EFEA)
    static let surface = Color(light: 0xFFFFFF, dark: 0x3A3431)
    /// The thin edge of floating cards: barely there on the warm page, and on the cocoa one it carries the edge the
    /// lighter card alone does not.
    static let hairline = Color(light: 0xE6DDD8, dark: 0x4D4541)
    /// The one accent: the coral of the AccentColor asset, fixed here so it never follows a tint.
    static let accent = Color(hex: 0xFF6B4A)
    /// The ground of Copy and Paste: the coral softened to a pastel. The coral itself is for thin marks (the Copied
    /// check, a selection ring, a switch).
    static let accentSoft = Color(light: 0xF6AE96, dark: 0xEFA188)
    /// Words and symbols on `accentSoft`: the light ink, fixed, since the peach is light in dark too.
    static let onAccent = Color(hex: 0x141416)
    /// The shadow under Copy and Paste: neutral, a little deeper on the cocoa page.
    static let accentShadow = Color(
        uiColor: UIColor { traits in
            .black.withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.22 : 0.12)
        })
    static let switchOn = accent
    /// Delete and other destructive text. System red is about 2.6:1 on the soft pill ground; this reads above 4.5:1.
    static let danger = Color(light: 0xB3261E, dark: 0xFF8A80)
    /// Secondary text is the ink at this opacity: above 4.5:1 on the page and on the pastel cards.
    static let mutedOpacity: Double = 0.7
    static let softFill = ink.opacity(0.07)
    static let target: CGFloat = 44

    /// Card grounds. Each has a light value and a deep, saturated one for dark mode, so the cards still read as
    /// colors at night rather than browns. The ink reads on both.
    enum Pastel {
        case lavender, mustard, mint, blush, sky

        var color: Color {
            switch self {
            case .lavender: Color(light: 0xBFC5F5, dark: 0x43468A)
            case .mustard: Color(light: 0xE8D477, dark: 0x6F5B1F)
            case .mint: Color(light: 0xCFE3DC, dark: 0x285449)
            case .blush: Color(light: 0xEBD9D0, dark: 0x5A3943)
            case .sky: Color(light: 0x7FA6E0, dark: 0x2C4C80)
            }
        }
    }

    enum Radius {
        static let card: CGFloat = 32
        static let swatch: CGFloat = 13
    }

    enum Space {
        static let page: CGFloat = 20
        static let gap: CGFloat = 8
    }

    static func headline(_ light: String, bold: String) -> Text {
        let lead = Text(verbatim: light).fontWeight(.light)
        let strong = Text(verbatim: bold).fontWeight(.heavy)
        return Text("\(lead)\(strong)")
    }

    static func title(_ style: Font.TextStyle, weight: Font.Weight = .heavy) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1)
    }

    init(light: UInt32, dark: UInt32) {
        self.init(
            uiColor: UIColor { traits in
                UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
            })
    }
}

private struct MotionModifier<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: Value

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

private struct MotionTransitionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let transition: AnyTransition

    func body(content: Content) -> some View {
        content.transition(reduceMotion ? .opacity : transition)
    }
}

extension View {
    func motionTransition(_ transition: AnyTransition) -> some View {
        modifier(MotionTransitionModifier(transition: transition))
    }

    /// `animation(_:value:)` that does nothing with Reduce Motion. Use it for every state-driven animation.
    func motion<Value: Equatable>(_ animation: Animation = .snappy, value: Value) -> some View {
        modifier(MotionModifier(animation: animation, value: value))
    }

    /// Floating bars and buttons: a solid card on the page with a soft shadow, the way Home's cards sit. Shott draws
    /// its own controls instead of Liquid Glass, so every control shares the pastel look.
    func floatingCard<S: Shape>(_ shape: S) -> some View {
        background(Theme.surface, in: shape)
            .overlay { shape.stroke(Theme.hairline, lineWidth: 1) }
            .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
    }
}
