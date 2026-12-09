import UIKit

/// Loads the bundled wallpapers and their thumbnails. They live in `Wallpapers.xcassets`, which only the app compiles,
/// so the share extension reads them from its containing app's bundle: the .appex sits in `Shott.app/PlugIns/`.
enum Wallpaper {
    /// The bundle that holds the wallpaper catalog: the app's own, or for the extension the app that contains it.
    static let bundle: Bundle = {
        let main = Bundle.main
        guard SharedContainer.isExtensionBundle(main.bundleURL) else { return main }
        let app = main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        return Bundle(url: app) ?? main
    }()

    /// The wallpaper named `name` (an id, or "<id>-thumb" for its small copy), or nil when it is not in the catalog.
    static func image(named name: String) -> UIImage? {
        UIImage(named: name, in: bundle, compatibleWith: nil)
    }
}
