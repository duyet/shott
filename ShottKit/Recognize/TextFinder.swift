import CoreGraphics
import CoreImage
import Foundation
import Vision

enum RecognizedItem: Sendable, Equatable {
    case text(String)
    case code(payload: String)
}

enum TextFinderError: Error, Equatable {
    case emptyRegion
}

/// What one look at a whole picture finds: a box per private detail, and a box per word. The words are kept for a
/// tap on one of them, so hiding a word never reads the picture a second time.
struct TextScan: Sendable {
    var sensitive: [PixelRect]
    var words: [PixelRect]
}

enum TextFinder {
    /// Whole word boxes in pixels of `image` (origin top-left) for every word that touches `rect`. Falls back to the
    /// line box when Vision gives no word box. A word the rect cuts through is read whole: Vision looks at the rect
    /// grown by about a line height above and below and about four line heights to each side, so the glyphs of a
    /// word outside it are read too, and the word's box is kept
    /// whole instead of cut at the edge of the rect.
    static func wordBoxes(in image: CGImage, rect: PixelRect) async throws -> [PixelRect] {
        _ = try Region(image, rect)
        let across = min(max(rect.height * 4, 96), 480)
        let down = min(max(rect.height, 24), 120)
        let grown = PixelRect(
            x: rect.x - across, y: rect.y - down, width: rect.width + 2 * across, height: rect.height + 2 * down)
        let region = try Region(image, grown)
        let target = rect.cgRect
        return try await Task.detached(priority: .userInitiated) {
            let request = textRequest(for: region)
            try VNImageRequestHandler(cgImage: region.image, options: [:]).perform([request])
            return wordBoxes(from: request.results ?? [], in: region).filter { word in
                let overlap = word.cgRect.intersection(target)
                return !overlap.isNull && overlap.width > 0 && overlap.height > 0
            }
        }.value
    }

    /// One box per private detail in the whole image (see `SensitiveText`), in pixels, origin top-left. Language
    /// correction is off: it rewrites addresses, codes and keys into words. A detail Vision can't box alone takes
    /// its whole line, so it is never left showing.
    static func sensitiveBoxes(in image: CGImage) async throws -> [PixelRect] {
        try await scan(in: image).sensitive
    }

    static func scan(in image: CGImage) async throws -> TextScan {
        let region = try Region(image, PixelRect(x: 0, y: 0, width: image.width, height: image.height))
        return try await Task.detached(priority: .userInitiated) {
            let request = textRequest(for: region)
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: region.image, options: [:]).perform([request])
            var boxes: [PixelRect] = []
            for observation in request.results ?? [] {
                guard let candidate = observation.topCandidates(1).first else { continue }
                for range in SensitiveText.ranges(in: candidate.string) {
                    let box = (try? candidate.boundingBox(for: range))?.boundingBox ?? observation.boundingBox
                    if let rect = pixelRect(box, in: region) { boxes.append(rect) }
                }
            }
            return TextScan(sensitive: boxes, words: wordBoxes(from: request.results ?? [], in: region))
        }.value
    }

    /// The text in `rect` and the QR codes in `codes`, or in `rect` when that is nil.
    static func recognize(in image: CGImage, rect: PixelRect, codes: PixelRect? = nil) async throws -> [RecognizedItem]
    {
        let region = try Region(image, rect)
        let codeRegion = try codes.map { try Region(image, $0) } ?? region
        return try await Task.detached(priority: .userInitiated) {
            let text = textRequest(for: region)
            let barcodes = VNDetectBarcodesRequest()
            barcodes.symbologies = [.qr]
            try VNImageRequestHandler(cgImage: region.image, options: [:]).perform([text])
            try VNImageRequestHandler(cgImage: codeRegion.image, options: [:]).perform([barcodes])

            var items: [RecognizedItem] = []
            var seen = Set<String>()
            var payloads = (barcodes.results ?? []).compactMap(\.payloadStringValue)
            if payloads.isEmpty { payloads = coreImagePayloads(in: codeRegion) }
            for payload in payloads where seen.insert(payload).inserted {
                items.append(.code(payload: payload))
            }
            let string = joinedText(from: text.results ?? [])
            if !string.isEmpty { items.append(.text(string)) }
            return items
        }.value
    }

    /// Vision's barcode request finds nothing in the iOS Simulator, so QR codes get a second chance here.
    private static func coreImagePayloads(in region: Region) -> [String] {
        let detector = CIDetector(
            ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        )
        let features = detector?.features(in: CIImage(cgImage: region.image)) ?? []
        return features.compactMap { ($0 as? CIQRCodeFeature)?.messageString }
    }

    private struct Region: Sendable {
        let image: CGImage
        let x: Int
        let y: Int

        init(_ source: CGImage, _ rect: PixelRect) throws {
            let bounds = CGRect(x: 0, y: 0, width: source.width, height: source.height)
            let clipped = rect.cgRect.intersection(bounds).integral.intersection(bounds)
            guard !clipped.isNull, clipped.width >= 1, clipped.height >= 1,
                let cropped = source.cropping(to: clipped)
            else { throw TextFinderError.emptyRegion }
            image = cropped
            x = Int(clipped.minX)
            y = Int(clipped.minY)
        }
    }

    private static func textRequest(for region: Region) -> VNRecognizeTextRequest {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        // Screenshots hold many languages. Reading en-US only found the Latin words of a mixed line, so a text box
        // shrank to them and left the rest showing.
        request.automaticallyDetectsLanguage = true
        // Vision skips text shorter than 1/32 of the image height by default; screenshots have smaller text.
        request.minimumTextHeight = Float(min(1.0 / 32.0, 12.0 / Double(region.image.height)))
        return request
    }

    private static func wordBoxes(from observations: [VNRecognizedTextObservation], in region: Region) -> [PixelRect] {
        var boxes: [PixelRect] = []
        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let text = candidate.string
            var lineBoxes: [CGRect] = []
            var index = text.startIndex
            while index < text.endIndex {
                if text[index].isWhitespace { index = text.index(after: index); continue }
                var end = index
                while end < text.endIndex, !text[end].isWhitespace { end = text.index(after: end) }
                if let word = try? candidate.boundingBox(for: index..<end) {
                    lineBoxes.append(word.boundingBox)
                } else {
                    lineBoxes = [observation.boundingBox]
                    break
                }
                index = end
            }
            boxes.append(contentsOf: lineBoxes.compactMap { pixelRect($0, in: region) })
        }
        return boxes
    }

    private static func pixelRect(_ n: CGRect, in region: Region) -> PixelRect? {
        let w = Double(region.image.width)
        let h = Double(region.image.height)
        let x0 = max(0, Int((n.minX * w).rounded(.down)))
        let x1 = min(region.image.width, Int((n.maxX * w).rounded(.up)))
        let y0 = max(0, Int(((1 - n.maxY) * h).rounded(.down)))
        let y1 = min(region.image.height, Int(((1 - n.minY) * h).rounded(.up)))
        guard x1 > x0, y1 > y0 else { return nil }
        return PixelRect(x: region.x + x0, y: region.y + y0, width: x1 - x0, height: y1 - y0)
    }

    /// Whether the gap between two lines this tall starts a new paragraph. Copied text gets a blank line there.
    static func isParagraphGap(_ gap: CGFloat, _ height: CGFloat, _ nextHeight: CGFloat) -> Bool {
        gap > 0.8 * max(height, nextHeight)
    }

    private static func joinedText(from observations: [VNRecognizedTextObservation]) -> String {
        let lines =
            observations
            .compactMap { observation in observation.topCandidates(1).first.map { (observation.boundingBox, $0.string) }
            }
            .sorted { $0.0.maxY > $1.0.maxY }
        var out = ""
        var previous: CGRect?
        for (box, string) in lines {
            if let previous {
                let gap = previous.minY - box.maxY
                out += isParagraphGap(gap, previous.height, box.height) ? "\n\n" : "\n"
            }
            out += string
            previous = box
        }
        return out
    }
}
