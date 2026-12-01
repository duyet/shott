import Foundation
import Testing
@testable import Shott

struct RecognizedCopyTests {
    @Test func nothingRecognizedGivesNothingToCopy() {
        #expect(RecognizedCopy([]) == nil)
        #expect(RecognizedCopy([.text("")]) == nil)
    }

    @Test func textGoesToTheClipboardAndPlainTextOffersNoLink() throws {
        let copy = try #require(RecognizedCopy([.text("Hello Shott 123")]))
        #expect(copy.text == "Hello Shott 123")
        #expect(copy.link == nil)
        #expect(copy.lineCount == 1)
    }

    @Test func aQRCodeAloneCopiesItsPayloadAndOffersItAsALink() throws {
        let copy = try #require(RecognizedCopy([.code(payload: "https://example.com/a?b=1")]))
        #expect(copy.text == "https://example.com/a?b=1")
        #expect(copy.link == URL(string: "https://example.com/a?b=1"))
    }

    @Test func textWinsTheClipboardButTheQRLinkIsStillOffered() throws {
        let copy = try #require(RecognizedCopy([.code(payload: "https://example.com"), .text("Scan to pay")]))
        #expect(copy.text == "Scan to pay")
        #expect(copy.link == URL(string: "https://example.com"))
    }

    @Test func aLinkInsideTheTextIsOffered() throws {
        let copy = try #require(RecognizedCopy([.text("Docs are at https://example.com/docs today")]))
        #expect(copy.link == URL(string: "https://example.com/docs"))
    }

    @Test func aPayloadThatIsNotAWebLinkOffersNoLink() throws {
        let copy = try #require(RecognizedCopy([.code(payload: "WIFI:S:home;T:WPA;P:secret;;")]))
        #expect(copy.text == "WIFI:S:home;T:WPA;P:secret;;")
        #expect(copy.link == nil)
    }

    @Test func joiningLinesMergesAWrappedParagraphAndKeepsTheLink() throws {
        let copy = try #require(RecognizedCopy([.text("Read more at\nhttps://example.com\nbefore Friday")]))
        #expect(copy.canJoinLines)
        #expect(copy.lineCount == 3)
        let joined = copy.joiningLines()
        #expect(joined.text == "Read more at https://example.com before Friday")
        #expect(joined.link == copy.link)
        #expect(!joined.canJoinLines)
    }
}
