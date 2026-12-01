import Foundation

enum TextJoin {
    /// Joins hard-wrapped lines of a paragraph with single spaces. Blank lines stay as paragraph breaks.
    static func joinLines(_ s: String) -> String {
        var paragraphs: [[Substring]] = [[]]
        let lines = s.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
        for line in lines {
            let words = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if words.isEmpty {
                if !(paragraphs.last?.isEmpty ?? true) { paragraphs.append([]) }
            } else {
                paragraphs[paragraphs.count - 1].append(contentsOf: words)
            }
        }
        return
            paragraphs
            .filter { !$0.isEmpty }
            .map { $0.joined(separator: " ") }
            .joined(separator: "\n\n")
    }
}
