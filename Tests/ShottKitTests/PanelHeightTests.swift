import Testing

@testable import Shott

@Suite struct PanelHeightTests {
    /// The sheets grow with Dynamic Type, so a larger text size gets a taller panel, up to a cap that leaves the
    /// picture room. A panel taller than the cap scrolls.
    @Test func aPanelGrowsWithTextSizeUpToACap() {
        for tool in EditorTool.allCases {
            let base = tool.panelHeight(scale: 1)
            #expect(tool.panelHeight(scale: 1.15) > base)
            #expect(abs(tool.panelHeight(scale: 3) - base * 1.3) < 0.001, "The height stops growing at 1.3 times")
            #expect(tool.panelHeight(scale: 0.8) == base, "Smaller text never shrinks a panel")
        }
    }
}
