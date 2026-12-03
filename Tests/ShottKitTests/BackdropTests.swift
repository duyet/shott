import Foundation
import Testing
@testable import Shott

struct BackdropTests {
    @Test func backdropSurvivesACodableRoundTrip() throws {
        let fills: [Fill] = [
            .solid(RGBA(0.1, 0.2, 0.3, 0.4)),
            .gradient(presetID: "dusk", style: .mesh, swapped: true, angle: 135),
            .wallpaper(wallpaperID: "dune", blur: 0.7),
            .photo(photoID: "0F8F5E0B-5A55-4A2A-9D43-2C0D5F2B7E11", blur: 0.4),
        ]
        for fill in fills {
            let backdrop = Backdrop(
                padding: 0.4, shadow: 0.6, inset: 0.2, outerRadius: 0.3, innerRadius: 0.8,
                aspect: .story9x16, offsetX: -0.5, offsetY: 0.25, fill: fill)
            let data = try JSONEncoder().encode(backdrop)
            #expect(try JSONDecoder().decode(Backdrop.self, from: data) == backdrop)
        }
    }

    @Test func presetCatalogMatchesTheContract() {
        #expect(BackdropPresets.gradients.count == 18)
        #expect(BackdropPresets.gradients.first?.id == "ocean")
        #expect(Set(BackdropPresets.gradients.map(\.id)).count == 18)
        #expect(BackdropPresets.gradients.allSatisfy { (2...4).contains($0.colors.count) })
        #expect(BackdropPresets.solids.count == 8)
        #expect(
            BackdropPresets.wallpaperIDs == [
                "meadow", "sorbet", "launch", "holo", "dune", "lagoon", "bloom", "pixel-sky", "mist", "mint", "canyon",
                "aurora",
            ])
    }

    @Test(arguments: BackdropPresets.gradients, GradientStyle.allCases)
    func everyPresetRendersWithoutBlackFrames(preset: GradientPreset, style: GradientStyle) throws {
        let backdrop = Backdrop(
            padding: 1, shadow: 0.5, fill: .gradient(presetID: preset.id, style: style, swapped: false, angle: 45))
        let document = RenderFixture.document(width: 200, height: 300, backdrop: backdrop, stripes: true)
        let image = try Renderer.render(document, maxPixel: 400)
        let grid = PixelGrid(image)

        for (x, y) in [(3, 3), (grid.width - 4, 3), (3, grid.height - 4), (grid.width - 4, grid.height - 4)] {
            let p = grid.pixel(x, y)
            #expect(p.a == 255)
            #expect(max(p.r, p.g, p.b) > 12)
        }
        Attachment.record(try Exporter.pngData(image), named: "\(preset.id)-\(style.rawValue).png")
    }
}
