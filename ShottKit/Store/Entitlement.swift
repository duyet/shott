import Foundation

enum ProFeature: Hashable, Sendable {
    case meshGradient
    case imageBackdrop
    case customPhotoBackdrop
    case setDefault
}

extension Fill {
    var proFeatures: Set<ProFeature> {
        switch self {
        case .solid:
            []
        case .gradient(_, let style, _, _):
            style == .mesh ? [.meshGradient] : []
        case .wallpaper:
            [.imageBackdrop]
        case .photo:
            [.imageBackdrop, .customPhotoBackdrop]
        }
    }
}

/// Everything in the document that needs Shott Pro to export. Empty means free.
func requiresPro(_ doc: ShotDocument) -> Set<ProFeature> {
    doc.backdrop?.fill.proFeatures ?? []
}
