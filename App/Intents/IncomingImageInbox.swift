import CoreGraphics
import Observation

/// Shortcut images waiting to open. One slot used to be overwritten, and a second deliver while the first was still
/// pending never reached Home, because Home only watched whether the slot was full.
@MainActor
@Observable
final class IncomingImageInbox {
    static let shared = IncomingImageInbox()

    private(set) var pending: [SourceImage] = []

    var next: SourceImage? { pending.first }

    func deliver(_ image: CGImage) {
        pending.append(SourceImage(image))
    }

    func take() -> SourceImage? {
        guard !pending.isEmpty else { return nil }
        return pending.removeFirst()
    }
}
