import CoreGraphics
import Foundation
import Testing
import Vision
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

    /// One scan as `TextFinder.sensitiveBoxes` asks Vision for it, built here so a test can change one thing.
    private static func scan(_ image: CGImage, detectsLanguage: Bool) throws -> (ms: Double, found: [String]) {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.automaticallyDetectsLanguage = detectsLanguage
        request.minimumTextHeight = Float(min(1.0 / 32.0, 12.0 / Double(image.height)))
        let start = ContinuousClock.now
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let elapsed = milliseconds(ContinuousClock.now - start)
        var found: [String] = []
        for observation in request.results ?? [] {
            guard let line = observation.topCandidates(1).first?.string else { continue }
            found += SensitiveText.ranges(in: line).map { String(line[$0]) }
        }
        return (elapsed, found.sorted())
    }

    /// The scan the app runs against two cheaper asks, in turn in one process: with language detection off, and on
    /// the screenshot drawn down to half its size. Printed, not held, and the app is not changed by it: a cheaper
    /// ask may only replace the app's when it is faster here and finds the same details ("same" is 1), and then
    /// only after it finds the same boxes on the fixtures of `SensitiveTextHidesTests` and
    /// `SensitiveTerminalOCRTests`. Hiding less is never a trade for speed. Ten scans take 30 to 45 seconds, so it
    /// runs only in a perf run.
    @Test(.perfRun) func theScanAgainstCheaperAsks() throws {
        let lines: [String] = (0..<24).map { index in
            switch index {
            case 3: "Reach me at jane@example.com"
            case 8: "Call +1 415 555 0134 after six"
            case 13: "Card 4242 4242 4242 4242"
            case 18: "Server at 192.168.10.24"
            default: "Line \(index) of an ordinary chat"
            }
        }
        let image = Fixtures.text(lines, width: 1179, height: 2556, fontSize: 56)
        let half = try Raster.scaled(image, to: PixelSize(width: image.width / 2, height: image.height / 2))
        _ = try Self.scan(image, detectsLanguage: true)
        var times: [[Double]] = [[], [], []]
        var found: [[String]] = [[], [], []]
        for _ in 0..<3 {
            let asks = try [
                Self.scan(image, detectsLanguage: true), Self.scan(image, detectsLanguage: false),
                Self.scan(half, detectsLanguage: true),
            ]
            for (index, ask) in asks.enumerated() {
                times[index].append(ask.ms)
                found[index] = ask.found
            }
        }
        let medians = times.map { Int(Layout.median($0).rounded()) }
        let line =
            "perf scan_old_ms=\(medians[0]) scan_found=\(found[0].count)"
            + " scan_no_language_detection_new_ms=\(medians[1])"
            + " scan_no_language_detection_same=\(found[1] == found[0] ? 1 : 0)"
            + " scan_half_size_new_ms=\(medians[2]) scan_half_size_same=\(found[2] == found[0] ? 1 : 0)"
        print(line)
        Attachment.record(Data(line.utf8), named: "perf-sensitive-scan-ab.txt")
        #expect(!found[0].isEmpty, "The scan the app runs finds the details in the fixture")
    }
}
