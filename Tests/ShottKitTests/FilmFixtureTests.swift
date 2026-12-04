import CoreGraphics
import Foundation
import Testing
import UIKit
import Vision
@testable import Shott

/// The launch film opens these fixtures in the editor. The screens with private details must open with boxes, and the
/// dashboard and the stat card with none, or the film's beat that Shott leaves ordinary numbers alone would show boxes
/// the app never draws. With `FILM_DIR` set (CI), the fixtures and the stat card's backdrop renders are written out for the
/// film, and CI puts the stat card in Photos for the share capture.
@Suite(.serialized)
struct FilmFixtureTests {
    private static let folder = ProcessInfo.processInfo.environment["FILM_DIR"].map {
        URL(fileURLWithPath: $0, isDirectory: true)
    }

    @Test(arguments: FilmFixture.allCases)
    func autoHideFindsPrivateDetailsOnlyWhereThereAreSome(fixture: FilmFixture) async throws {
        let image = fixture.make()
        #expect(CGFloat(image.width) == fixture.size.width)
        #expect(CGFloat(image.height) == fixture.size.height)
        let found = try await TextFinder.sensitiveBoxes(in: image).count
        // The film never states a count, so it is reported here rather than pinned.
        print("film \(fixture.rawValue) hides=\(found)")
        for line in try Self.read(image) { print("film \(fixture.rawValue) read=\(line)") }
        switch fixture {
        case .receipt, .terminal, .chat:
            #expect(found > 0, "\(fixture.rawValue) should open with its private details hidden")
        case .bug, .post:
            #expect(found == 0, "\(fixture.rawValue) has nothing private")
        }
        try write(Exporter.pngData(image), as: "fixture-\(fixture.rawValue).png")
    }

    /// The stat card at each backdrop the film's post edit picks, rendered as Copy exports it.
    @Test func thePostEditGrowsAFrameWithEachBackdrop() throws {
        let sorbet = Fill.gradient(presetID: "sorbet", style: .linear, swapped: false, angle: 0)
        let backdrops: [Backdrop?] = [
            nil, Backdrop(), Backdrop(fill: .wallpaper(wallpaperID: "meadow", blur: 0)), Backdrop(fill: sorbet),
            Backdrop(shadow: 1, fill: sorbet),
        ]
        let source = SourceImage(FilmFixture.post.make())
        for (index, backdrop) in backdrops.enumerated() {
            let image = try Renderer.render(ShotDocument(source: source, backdrop: backdrop))
            if backdrop == nil {
                #expect(image.width == 1179)
            } else {
                #expect(image.width > 1179, "A backdrop frames the card")
            }
            try write(Exporter.pngData(image), as: "film-export-post-0\(index + 1).png")
        }
    }

    /// Temporary: what Vision reads from key lines drawn like the terminal's, and what SensitiveText finds in it.
    @Test func probeKeyLines() throws {
        let candidates = [
            "api_key=3f9a2b7c1d8e4f60a5b2", "API_KEY=3f9a2b7c1d8e4f60a5b2", "API_TOKEN=3f9a2b7c1d8e4f60a5b2",
            "API_KEY=9f86d081884c7d659a2feaa0c55ad015", "API_KEY=Xk9fQ2mL7vR4tB8wN3pZ6hJ1",
            "api_key: 3f9a2b7c1d8e4f60a5b2", "API_KEY=\"3f9a2b7c1d8e4f60a5b2\"", "DB_PASSWORD=hunter2-horse",
        ]
        let size = CGSize(width: 1179, height: 2556)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let font = UIFont.monospacedSystemFont(ofSize: 40, weight: .regular)
        let ink = UIColor(red: 0.91, green: 0.91, blue: 0.92, alpha: 1)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 0.063, green: 0.067, blue: 0.078, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (index, line) in candidates.enumerated() {
                let center = size.height * (0.10 + 0.068 * CGFloat(index))
                (line as NSString).draw(
                    at: CGPoint(x: 53, y: center - font.lineHeight / 2),
                    withAttributes: [.font: font, .foregroundColor: ink])
            }
        }
        let cgImage = try #require(image.cgImage)
        for line in try Self.read(cgImage) {
            print("film probe read=\(line) found=\(SensitiveText.ranges(in: line).map { String(line[$0]) })")
        }
    }

    /// The lines Vision reads, with the settings `TextFinder.sensitiveBoxes` uses.
    private static func read(_ image: CGImage) throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.automaticallyDetectsLanguage = true
        request.minimumTextHeight = Float(min(1.0 / 32.0, 12.0 / Double(image.height)))
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    private func write(_ png: Data, as name: String) throws {
        guard let folder = Self.folder else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png.write(to: folder.appendingPathComponent(name))
    }
}
