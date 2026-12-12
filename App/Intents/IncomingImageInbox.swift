import CoreGraphics
import Observation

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
