import Testing
import UIKit
@testable import Shott

struct WallpaperTests {
    static let names = ["dune", "bloom", "launch", "meadow", "pixel-sky", "canyon", "mist", "aurora"]

    @Test(arguments: names)
    func wallpaperResolvesToAnAsset(name: String) {
        #expect(UIImage(named: name) != nil)
    }
}
