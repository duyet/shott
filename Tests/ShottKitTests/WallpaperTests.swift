import Testing
import UIKit
@testable import Shott

struct WallpaperTests {
    static let names = [
        "meadow", "sorbet", "launch", "holo", "dune", "lagoon",
        "bloom", "pixel-sky", "mist", "mint", "canyon", "aurora",
    ]

    @Test(arguments: names)
    func wallpaperResolvesToAnAsset(name: String) {
        #expect(Wallpaper.image(named: name) != nil)
    }

    /// The Backdrop panel's tiles use these, so the share extension never decodes twelve 2048 px wallpapers at once.
    @Test(arguments: names)
    func eachWallpaperHasASmallThumbnail(name: String) throws {
        let thumb = try #require(Wallpaper.image(named: "\(name)-thumb")?.cgImage)
        #expect(max(thumb.width, thumb.height) <= 200)
    }
}
