import CoreGraphics
import Observation

/// Hands an image from an entry point such as the App Intent to whichever screen opens the editor.
@MainActor
@Observable
final class IncomingImageInbox {
    static let shared = IncomingImageInbox()

    private(set) var pending: SourceImage?

    func deliver(_ image: CGImage) {
        pending = SourceImage(image)
    }

    func take() -> SourceImage? {
        defer { pending = nil }
        return pending
    }
}
