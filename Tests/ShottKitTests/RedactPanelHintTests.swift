import Testing

@testable import Shott

@Suite struct RedactPanelHintTests {
    /// The hint sits under the strength slider in a short panel, so it stays one sentence. A second sentence was cut
    /// through the middle of its line.
    @Test func theHintIsOneShortSentence() {
        let hint = RedactPanel.hint
        #expect(hint.filter { $0 == "." }.count == 1)
        #expect(hint.hasSuffix("."))
        #expect(hint.count <= 70)
    }

    /// A style with a strength slider leaves no room for the hint in the 340 point panel, so it stays out.
    @Test func theHintIsLeftOutWhereTheSliderShows() {
        #expect(!RedactPanel.showsHint(for: .blur))
        #expect(!RedactPanel.showsHint(for: .pixelate))
        #expect(RedactPanel.showsHint(for: .solid))
        #expect(RedactPanel.showsHint(for: .erase))
    }
}
