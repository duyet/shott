import CoreGraphics
import Testing
import UIKit
@testable import Shott

/// A terminal or an editor shows its secrets as env lines in a monospace font. Vision reads some of those letters as
/// look-alikes from other scripts ("api_key" came back with a Cyrillic p and i on the CI simulator), so the name
/// patterns never matched and the values stayed showing. This runs the real pass on such a screen: every key line is
/// boxed, and the ordinary lines around it are not.
@Suite(.serialized)
struct SensitiveTerminalOCRTests {
    static let size = CGSize(width: 1179, height: 2556)
    static let origin: CGFloat = 53
    static let font = UIFont.monospacedSystemFont(ofSize: 40, weight: .regular)

    /// The lines are chosen so no value is found alone: a 20 character hex run, hyphenated words and short words.
    private static let lines: [(text: String, secret: Bool)] = [
        ("$ cat .env", false), ("NODE_ENV=production", false), ("API_KEY=3f9a2b7c1d8e4f60a5b2", true),
        ("PORT=3000", false), ("SECRET_TOKEN=s3cr3t-v4lu3-x9", true), ("DB_PASSWORD=hunter2-horse", true),
        ("LOG_LEVEL=debug", false), ("STRIPE_SECRET=ab12-cd34-ef56-gh78", true),
        ("api_key=3f9a2b7c1d8e4f60a5b2", true), ("password=hunter2-horse", true),
    ]

    /// Light text on a dark screen, one line per entry from the top, the way the launch film draws its terminal.
    static func screen(_ lines: [String]) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let ink = UIColor(red: 0.91, green: 0.91, blue: 0.92, alpha: 1)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 0.063, green: 0.067, blue: 0.078, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (index, line) in lines.enumerated() {
                (line as NSString).draw(
                    at: CGPoint(x: origin, y: center(of: index) - font.lineHeight / 2),
                    withAttributes: [.font: font, .foregroundColor: ink])
            }
        }.cgImage
    }

    static func center(of line: Int) -> CGFloat { size.height * (0.10 + 0.068 * CGFloat(line)) }

    @Test func autoHideBoxesEveryUpperCaseKeyLineAndNothingElse() async throws {
        let image = try #require(Self.screen(Self.lines.map(\.text)))
        let boxes = try await TextFinder.sensitiveBoxes(in: image)
        for (index, line) in Self.lines.enumerated() {
            let center = Int(Self.center(of: index))
            let hits = boxes.filter { $0.y <= center && center <= $0.y + $0.height }
            if line.secret {
                #expect(!hits.isEmpty, "\(line.text) should be boxed. Boxes: \(boxes)")
                let right = Self.origin + (line.text as NSString).size(withAttributes: [.font: Self.font]).width
                #expect(
                    hits.contains { CGFloat($0.x + $0.width) >= right - 40 },
                    "\(line.text) should be boxed to its end. Boxes: \(hits)")
            } else {
                #expect(hits.isEmpty, "\(line.text) should be left alone. Boxes: \(hits)")
            }
        }
    }
}
