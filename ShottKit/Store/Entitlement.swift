import Foundation

enum ProFeature: Hashable, Sendable {
    case meshGradient
    case imageBackdrop
    case customPhotoBackdrop
    case setDefault
}

/// Wallpaper IDs with this prefix name a photo the user picked, not a bundled asset.
let customPhotoWallpaperPrefix = "photo:"

extension Fill {
    var proFeatures: Set<ProFeature> {
        switch self {
        case .solid:
            []
        case .gradient(_, let style, _, _):
            style == .mesh ? [.meshGradient] : []
        case .wallpaper(let wallpaperID, _):
            wallpaperID.hasPrefix(customPhotoWallpaperPrefix)
                ? [.imageBackdrop, .customPhotoBackdrop] : [.imageBackdrop]
        }
    }
}

/// Everything in the document that needs Shott Pro to export. Empty means free.
func requiresPro(_ doc: ShotDocument) -> Set<ProFeature> {
    doc.backdrop?.fill.proFeatures ?? []
}
