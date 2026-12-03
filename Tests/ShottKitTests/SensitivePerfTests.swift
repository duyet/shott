import CoreGraphics
import Foundation
import Testing
@testable import Shott

/// Auto-hide runs on every new screenshot, so it must stay quick.
@Suite(.serialized)
struct SensitivePerfTests {
    private static func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
    }

    /// The patterns run on every line Vision reads. A long chat is a few hundred lines.
    @Test func matchingAScreenOfLinesIsInstant() {
        let lines = (0..<300).map { i in
            i % 10 == 0
                ? "Ping me at jane\(i)@example.com or +1 415 555 01\(i % 10)\(i % 7)"
                : "Message number \(i), see you at 10:30"
        }
        _ = SensitiveText.ranges(in: lines[0])
        let elapsed = Self.milliseconds(
            ContinuousClock().measure { for line in lines { _ = SensitiveText.ranges(in: line) } })
        let line = "perf sensitive_match_ms=\(Int(elapsed.rounded())) lines=\(lines.count)"
        print(line)
        Attachment.record(Data(line.utf8), named: "perf-sensitive.txt")
        #expect(elapsed < 500, "matching regressed: \(elapsed) ms")
    }

    /// One Vision pass over a full iPhone screenshot. CI runs Vision on the CPU, several times slower than an iPhone,
    /// so the ceiling catches a runaway (a second pass, a per-line request), not normal runner speed.
    @Test func aFullScreenshotIsReadOnce() async throws {
        let lines = (0..<24).map { $0 == 12 ? "Reach me at jane@example.com" : "Line \($0) of an ordinary chat" }
        let image = Fixtures.text(lines, width: 1179, height: 2556, fontSize: 56)
        let start = ContinuousClock.now
        let boxes = try await TextFinder.sensitiveBoxes(in: image)
        let elapsed = Self.milliseconds(ContinuousClock.now - start)
        let line = "perf sensitive_scan_ms=\(Int(elapsed.rounded())) boxes=\(boxes.count)"
        print(line)
        Attachment.record(Data(line.utf8), named: "perf-sensitive-scan.txt")
        #expect(boxes.count == 1)
        #expect(elapsed < 15000)
    }

    /// A 12 MP photo shared to "Edit in Shott" is read whole at the accurate level with text down to 12 pixels, and
    /// Copy waits for it. The ceiling is a runaway guard on a CI CPU, not the time on an iPhone.
    @Test func aTwelveMegapixelPhotoIsReadOnceToo() async throws {
        let lines = (0..<24).map { $0 == 12 ? "Reach me at jane@example.com" : "Line \($0) of an ordinary chat" }
        let image = Fixtures.text(lines, width: 3024, height: 4032, fontSize: 96)
        let start = ContinuousClock.now
        let boxes = try await TextFinder.sensitiveBoxes(in: image)
        let elapsed = Self.milliseconds(ContinuousClock.now - start)
        let line = "perf sensitive_scan_12mp_ms=\(Int(elapsed.rounded())) boxes=\(boxes.count)"
        print(line)
        Attachment.record(Data(line.utf8), named: "perf-sensitive-scan-12mp.txt")
        #expect(boxes.count == 1)
        #expect(elapsed < 45000)
    }
}
