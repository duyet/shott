import Foundation
import Testing
@testable import Shott

struct RedactionDrawnTests {
    @Test func theDrawnAreaRoundTripsThroughASavedEdit() throws {
        let word = PixelRect(x: 12, y: 12, width: 20, height: 8)
        let redaction = Redaction(
            rect: PixelRect(x: 10, y: 10, width: 24, height: 12), style: .blur, target: .text(boxes: [word]),
            drawn: PixelRect(x: 0, y: 0, width: 100, height: 40))
        let decoded = try JSONDecoder().decode(Redaction.self, from: JSONEncoder().encode(redaction))
        #expect(decoded == redaction)
        #expect(decoded.drawn == PixelRect(x: 0, y: 0, width: 100, height: 40))
    }

    /// Edits saved before a box remembered what was drawn have no key, and Area on them covers the outline as before.
    @Test func anEditSavedBeforeTheDrawnAreaOpensWithNone() throws {
        let old =
            #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","rect":{"x":0,"y":0,"width":4,"height":4},"#
            + #""style":"blur","target":{"area":{}}}"#
        let decoded = try JSONDecoder().decode(Redaction.self, from: Data(old.utf8))
        #expect(decoded.drawn == nil)
    }
}
