import UIKit

/// Loads the bundled wallpapers and their thumbnails. They live in `Wallpapers.xcassets`, which only the app compiles,
/// so the share extension reads them from its containing app's bundle: the .appex sits in `Shott.app/PlugIns/`.
enum Wallpaper {
    static let bundle: Bundle = {
        let main = Bundle.main
        guard SharedContainer.isExtensionBundle(main.bundleURL) else { return main }
        let app = main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        return Bundle(url: app) ?? main
    }()

    static func image(named name: String) -> UIImage? {
        UIImage(named: name, in: bundle, compatibleWith: nil)
    }
}
