import Testing
@testable import Shott

/// Auto-hide skips a private detail only when a box already hides all of it. A half-hidden email is worse than a
/// second box on top of the first.
struct SensitiveTextHidesTests {
    private let word = PixelRect(x: 100, y: 100, width: 200, height: 40)

    /// A hand-drawn text box that covers the left half of an email used to count as hiding it, because half of the
    /// detail overlapped a word box. The other half stayed visible.
    @Test func aTextBoxThatCoversHalfADetailDoesNotHideIt() {
        let detail = PixelRect(x: 100, y: 100, width: 200, height: 40)
        let half = PixelRect(x: 100, y: 100, width: 100, height: 40)
        let box = Redaction(rect: half, style: .blur, target: .text(boxes: [half]))
        #expect(!box.hides(detail))
    }

    /// Two word boxes that overlap each other counted twice, so together they passed half of a detail.
    @Test func overlappingWordBoxesDoNotAddUp() {
        let detail = PixelRect(x: 100, y: 100, width: 200, height: 40)
        let left = PixelRect(x: 100, y: 100, width: 60, height: 40)
        let box = Redaction(rect: left, style: .blur, target: .text(boxes: [left, left]))
        #expect(!box.hides(detail))
    }

    /// What the burn-in covers is the padded word, so a detail that sits in that margin is hidden.
    @Test func aTextBoxHidesADetailInsideItsPaddedWord() {
        let inner = PixelRect(x: 102, y: 102, width: 196, height: 36)
        let box = Redaction(rect: word, style: .blur, target: .text(boxes: [word]))
        #expect(box.hides(inner))
        #expect(box.hides(word))
    }
}
