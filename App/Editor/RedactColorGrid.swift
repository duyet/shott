import SwiftUI

/// The fuller set of colors behind the More colors dot and a hold on a color: one row of grays, then eight hues from
/// pale to dark. A fixed grid keeps the pastel look and gives every color a name to read out.
enum RedactPalette {
    struct Swatch: Identifiable, Hashable {
        let name: String
        let rgb: UInt32
        var id: UInt32 { rgb }
    }

    private static let hues = ["red", "orange", "yellow", "green", "teal", "blue", "purple", "pink"]

    private static let grays: [Swatch] = [
        Swatch(name: "Pure white", rgb: 0xFFFFFF), Swatch(name: "Pale gray", rgb: 0xE5E5EA),
        Swatch(name: "Light gray", rgb: 0xC7C7CC), Swatch(name: "Silver", rgb: 0xAEAEB2),
        Swatch(name: "Dark gray", rgb: 0x636366), Swatch(name: "Slate", rgb: 0x48484A),
        Swatch(name: "Charcoal", rgb: 0x2C2C2E), Swatch(name: "Pure black", rgb: 0x000000),
    ]

    private static let shades: [(name: String, colors: [UInt32])] = [
        ("Pale", [0xFFC7C7, 0xFFE1C7, 0xFFF4C7, 0xC7FFD5, 0xC7FFFA, 0xC7DEFF, 0xE3C7FF, 0xFFC7E3]),
        ("Light", [0xFF8080, 0xFFBB80, 0xFFE580, 0x80FF9F, 0x80FFF4, 0x80B5FF, 0xBF80FF, 0xFF80BF]),
        ("Bright", [0xF52C2C, 0xF58A2C, 0xF5CD2C, 0x2CF55E, 0x2CF5E4, 0x2C80F5, 0x902CF5, 0xF52C90]),
        ("Dark", [0x941616, 0x945116, 0x947B16, 0x169436, 0x169489, 0x164B94, 0x551694, 0x941655]),
    ]

    /// Top to bottom: the grays, then each shade of the eight hues.
    static let rows: [[Swatch]] =
        [grays]
        + shades.map { shade in
            zip(hues, shade.colors).map { Swatch(name: "\(shade.name) \($0)", rgb: $1) }
        }

    static func name(of rgb: UInt32) -> String? {
        rows.joined().first { $0.rgb == rgb }?.name
    }
}

/// The fuller set of colors as a grid of dots, for a box, a line, an arrow or a note. One tap hands the color to
/// `pick`. `current` is nil when none of them is the picked one. `prefix` starts each dot's identifier.
struct RedactColorGrid: View {
    let current: RedactTint?
    var prefix = "redact"
    let pick: (RedactTint) -> Void

    var body: some View {
        Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(RedactPalette.rows, id: \.self) { row in
                GridRow {
                    ForEach(row) { swatch in
                        let tint = RedactTint.custom(rgb: swatch.rgb)
                        let isSelected = tint == current
                        Button {
                            pick(tint)
                        } label: {
                            RedactColorDot(color: tint.color, isSelected: isSelected, size: 30)
                        }
                        .buttonStyle(PressScaleButtonStyle())
                        .accessibilityLabel(swatch.name)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .accessibilityIdentifier("\(prefix).color.\(tint.storage)")
                    }
                }
            }
        }
        .motion(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }
}
