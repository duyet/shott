import Foundation
import Testing
@testable import Shott

struct RedactTintTests {
    private func json(_ redaction: Redaction) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(redaction)) as? [String: Any])
    }

    private func decode(tint: String) throws -> Redaction {
        var saved = try json(Redaction(rect: PixelRect(x: 1, y: 2, width: 3, height: 4), style: .solid))
        saved["tint"] = tint
        return try JSONDecoder().decode(Redaction.self, from: JSONSerialization.data(withJSONObject: saved))
    }

    /// Recents saved before custom colors hold a preset by its name. They must open with the same color, and a
    /// preset must still be saved that way, so an older build can open a newer edit.
    @Test(arguments: [("gray", RedactTint.gray), ("ink", .ink), ("white", .white), ("coral", .coral), ("blue", .blue)])
    func aPresetIsSavedByItsName(name: String, tint: RedactTint) throws {
        #expect(try decode(tint: name).tint == tint)
        let saved = try json(Redaction(rect: PixelRect(x: 0, y: 0, width: 4, height: 4), style: .blur, tint: tint))
        #expect(saved["tint"] as? String == name)
    }

    @Test func aCustomColorIsSavedAsRGBAndComesBackTheSame() throws {
        let custom = Redaction(
            rect: PixelRect(x: 0, y: 0, width: 4, height: 4), style: .solid, tint: .custom(rgb: 0x0A2CF5))
        #expect(try json(custom)["tint"] as? String == "#0A2CF5")
        let back = try JSONDecoder().decode(Redaction.self, from: JSONEncoder().encode(custom))
        #expect(back == custom)
        #expect(back.tint.rgb == 0x0A2CF5)
    }

    /// Issue #17: an erase with Gray fills from the ground and adds no wash, so only Erase shows Gray as a clear
    /// "None" dot. Under the other styles Gray is a gray wash and keeps its name.
    @Test func onlyEraseShowsGrayAsNoColor() {
        #expect(RedactStyle.erase.clearTint == .gray)
        for style in RedactStyle.allCases where style != .erase { #expect(style.clearTint == nil) }
    }

    /// A tint that is neither a preset nor a color must not open as some other color without a word.
    @Test(arguments: ["teal", "#12345", "#GGGGGG", "#+12345", ""])
    func anUnknownTintFailsToDecode(name: String) {
        #expect(throws: DecodingError.self) { _ = try decode(tint: name) }
    }

    /// The picked custom color is the color that lands in the exported pixels.
    @Test func aCustomColorIsTheColorOfTheBar() throws {
        let image = Fixtures.noise(width: 40, height: 30)
        let rect = PixelRect(x: 5, y: 5, width: 20, height: 10)
        let out = Fixtures.pixels(
            try Redactor.apply([Redaction(rect: rect, style: .solid, tint: .custom(rgb: 0x2CF5E4))], to: image))
        let i = (10 * 40 + 12) * 4
        #expect(Array(out[i..<(i + 3)]) == [0x2C, 0xF5, 0xE4])
    }

    /// Every color in the fuller set is its own color with its own name, so a tap picks one dot and VoiceOver can
    /// tell them apart.
    @Test func theFullerSetOfColorsHasNoDuplicates() {
        let swatches = RedactPalette.rows.joined()
        #expect(RedactPalette.rows.count == 5)
        #expect(RedactPalette.rows.allSatisfy { $0.count == 8 })
        #expect(Set(swatches.map(\.rgb)).count == swatches.count)
        #expect(Set(swatches.map(\.name)).count == swatches.count)
        #expect(RedactTint.custom(rgb: 0x2CF5E4).title == "Bright teal")
        #expect(RedactTint.custom(rgb: 0x123456).title == "Custom")
    }
}
