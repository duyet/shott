import CoreGraphics
import Testing
@testable import Shott

struct CropGeometryTests {
    private let bounds = CGRect(x: 0, y: 0, width: 1000, height: 2000)

    @Test func cornerDragStopsAtTheImageEdge() {
        let start = CGRect(x: 100, y: 100, width: 500, height: 500)
        let result = CropGeometry.adjust(
            start, handle: .topLeading, by: CGSize(width: -900, height: -900), ratio: nil, bounds: bounds)
        #expect(result == CGRect(x: 0, y: 0, width: 600, height: 600))
    }

    @Test func cornerDragKeepsTheOppositeCornerFixed() {
        let start = CGRect(x: 100, y: 100, width: 500, height: 500)
        let result = CropGeometry.adjust(
            start, handle: .bottomTrailing, by: CGSize(width: -200, height: 100), ratio: nil, bounds: bounds)
        #expect(result == CGRect(x: 100, y: 100, width: 300, height: 600))
    }

    @Test func lockedRatioSurvivesAnyDrag() {
        let start = CGRect(x: 0, y: 0, width: 400, height: 400)
        let result = CropGeometry.adjust(
            start, handle: .bottomTrailing, by: CGSize(width: 500, height: 37), ratio: 1, bounds: bounds)
        #expect(abs(result.width - result.height) < 0.001)
        #expect(bounds.contains(result))
    }

    @Test func cropNeverCollapses() {
        let start = CGRect(x: 100, y: 100, width: 500, height: 500)
        let result = CropGeometry.adjust(
            start, handle: .topTrailing, by: CGSize(width: -2000, height: 2000), ratio: nil, bounds: bounds)
        #expect(result.width >= CropGeometry.minSide)
        #expect(result.height >= CropGeometry.minSide)
    }

    @Test func movingStaysInsideTheImage() {
        let start = CGRect(x: 100, y: 100, width: 500, height: 500)
        let result = CropGeometry.adjust(
            start, handle: .move, by: CGSize(width: 5000, height: -5000), ratio: nil, bounds: bounds)
        #expect(result == CGRect(x: 500, y: 0, width: 500, height: 500))
    }

    @Test func aspectPresetIsTheLargestCenteredRect() {
        let rect = CropGeometry.centeredRect(ratio: 1, in: PixelSize(width: 1179, height: 2556))
        #expect(rect.width == 1179)
        #expect(rect.height == 1179)
        #expect(abs(rect.y - (2556 - 1179) / 2) <= 1)
    }
}
