import SwiftUI
import UIKit

/// Shott's one look: pastel cards on a warm page, near-black ink, and a single coral accent.
/// Every screen, the editor included, follows the system appearance.
enum Theme {
    static let page = Color(light: 0xF3E9E4, dark: 0x121114)
    static let ink = Color(light: 0x141416, dark: 0xF4F1EE)
    /// Neutral cards and list rows.
    static let surface = Color(light: 0xFFFFFF, dark: 0x1D1C20)
    /// The one accent: the coral of the AccentColor asset, fixed here so it never follows a tint.
    static let accent = Color(hex: 0xFF6B4A)
    /// Text and symbols on the accent.
    static let onAccent = Color(hex: 0x141416)

    /// Card grounds. Each has a light value and a muted one for dark mode, and the ink reads on both.
    enum Pastel: CaseIterable {
        case lavender, mustard, mint, blush, sky, sage, coral

        var color: Color {
            switch self {
            case .lavender: Color(light: 0xBFC5F5, dark: 0x3A3C63)
            case .mustard: Color(light: 0xE8D477, dark: 0x5A4F25)
            case .mint: Color(light: 0xCFE3DC, dark: 0x2E4841)
            case .blush: Color(light: 0xEBD9D0, dark: 0x46372F)
            case .sky: Color(light: 0x7FA6E0, dark: 0x2E4466)
            case .sage: Color(light: 0x8FA06A, dark: 0x3C4A2B)
            case .coral: Color(light: 0xE38A72, dark: 0x69392D)
            }
        }
    }

    /// Actions are capsules. Cards are 32, and nothing else has its own radius.
    enum Radius {
        static let card: CGFloat = 32
        static let swatch: CGFloat = 13
    }

    enum Space {
        static let page: CGFloat = 20
        static let gap: CGFloat = 8
    }

    /// A heading that mixes a light weight with one bold phrase, as "Make your **screenshots** shine".
    static func headline(_ light: String, bold: String, _ tail: String = "") -> Text {
        let lead = Text(verbatim: light).fontWeight(.light)
        let strong = Text(verbatim: bold).fontWeight(.heavy)
        let rest = Text(verbatim: tail).fontWeight(.light)
        return Text("\(lead)\(strong)\(rest)")
    }

    /// SF Pro Rounded, for titles only. Body text stays in the system face.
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

extension View {
    /// Floating bars and buttons: a solid card on the page with a soft shadow, the way Home's cards sit. Shott draws
    /// its own controls instead of Liquid Glass, so every control shares the pastel look.
    func floatingCard<S: Shape>(_ shape: S) -> some View {
        background(Theme.surface, in: shape)
            .overlay { shape.stroke(Theme.ink.opacity(0.06), lineWidth: 1) }
            .shadow(color: .black.opacity(0.10), radius: 14, y: 6)
    }
}
