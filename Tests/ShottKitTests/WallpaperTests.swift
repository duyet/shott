import Testing
import UIKit
@testable import Shott

struct WallpaperTests {
    static let names = ["dune", "bloom", "launch", "meadow", "pixel-sky", "canyon", "mist", "aurora"]

    @Test(arguments: names)
    func wallpaperResolvesToAnAsset(name: String) {
        #expect(UIImage(named: name) != nil)
    }

    /// The Backdrop panel's tiles use these, so the share extension never decodes eight 2048 px wallpapers at once.
    @Test(arguments: names)
    func eachWallpaperHasASmallThumbnail(name: String) throws {
        let thumb = try #require(UIImage(named: "\(name)-thumb")?.cgImage)
        #expect(max(thumb.width, thumb.height) <= 200)
    }
}
