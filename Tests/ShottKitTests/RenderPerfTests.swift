import Foundation
import Testing
@testable import Shott

struct RenderPerfTests {
    private static func median(_ samples: [Double]) -> Double {
        let sorted = samples.sorted()
        return (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
    }

    private static func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
    }

    private static func sample(_ work: () throws -> Void) rethrows -> Double {
        var samples: [Double] = []
        for _ in 0..<10 { samples.append(milliseconds(try ContinuousClock().measure(work))) }
        return median(samples)
    }

    @Test func previewAndExportStayFastOnAnIPhoneScreenshot() throws {
        let backdrop = Backdrop(fill: .gradient(presetID: "ocean", style: .mesh, swapped: false, angle: 30))
        let document = RenderFixture.document(width: 1179, height: 2556, backdrop: backdrop, stripes: true)
        _ = try Renderer.render(document, maxPixel: 1200)
        _ = try Renderer.render(document)

        let preview = try Self.sample { _ = try Renderer.render(document, maxPixel: 1200) }
        let export = try Self.sample { _ = try Renderer.render(document) }
        let line = "perf preview_ms=\(String(format: "%.1f", preview)) export_ms=\(String(format: "%.1f", export))"
        print(line)
        Attachment.record(Data(line.utf8), named: "perf.txt")

        #expect(preview < 500, "preview render regressed: \(preview) ms")
        #expect(export < 5000, "export render regressed: \(export) ms")
    }
}
