import Foundation

/// What a hold on the image puts on the clipboard for a set of recognized items, and the link it can offer to open.
struct RecognizedCopy: Equatable, Sendable {
    let text: String
    let link: URL?

    /// Text wins the clipboard. With no text, the QR payloads go there. Nothing recognized gives nil.
    init?(_ items: [RecognizedItem]) {
        var texts: [String] = []
        var payloads: [String] = []
        for item in items {
            switch item {
            case .text(let string): texts.append(string)
            case .code(let payload): payloads.append(payload)
            }
        }
        let text = texts.isEmpty ? payloads.joined(separator: "\n") : texts.joined(separator: "\n\n")
        guard !text.isEmpty else { return nil }
        self.text = text
        self.link = (payloads + texts).lazy.compactMap(Self.webLink).first
    }

    private init(text: String, link: URL?) {
        self.text = text
        self.link = link
    }

    var lineCount: Int { text.split(whereSeparator: \.isNewline).count }
    var canJoinLines: Bool { TextJoin.joinLines(text) != text }

    /// The same copy with each paragraph's hard-wrapped lines joined.
    func joiningLines() -> RecognizedCopy {
        RecognizedCopy(text: TextJoin.joinLines(text), link: link)
    }

    /// The first http or https link in the string. A bare domain such as example.com counts.
    static func webLink(in string: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(string.startIndex..., in: string)
        for match in detector.matches(in: string, range: range) {
            if let url = match.url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
                return url
            }
        }
        return nil
    }
}
