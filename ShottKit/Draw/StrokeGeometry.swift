import CoreGraphics

/// The shape of a free stroke, in whatever space its points are in. The renderer, the live line under the finger and
/// the hit test all build on it, so they agree.
enum StrokeGeometry {
    /// The thinnest and the thickest line of each kind, as shares of the picture's short side.
    static func widthRange(_ kind: StrokeKind) -> ClosedRange<Double> {
        switch kind {
        case .pen: 0.003...0.03
        case .marker: 0.015...0.08
        }
    }

    /// The line width in image pixels for a 0...1 width, so a stroke keeps its weight on any size of picture.
    static func lineWidth(_ kind: StrokeKind, width: Double, shortSide: Double) -> Double {
        let range = widthRange(kind)
        let share = range.lowerBound + min(max(width, 0), 1) * (range.upperBound - range.lowerBound)
        return max(share * shortSide, 1)
    }

    /// How far, in image pixels, a kept point may sit from the line that replaces the dropped ones.
    static let tolerance = 0.75

    /// The points with every one dropped that lies within `tolerance` of the line through its kept neighbours
    /// (Ramer-Douglas-Peucker). The first and the last point are always kept.
    static func simplified(_ points: [PixelPoint], tolerance: Double = tolerance) -> [PixelPoint] {
        guard points.count > 2 else { return points }
        var keep = [Bool](repeating: false, count: points.count)
        keep[0] = true
        keep[points.count - 1] = true
        var spans = [(0, points.count - 1)]
        while let span = spans.popLast() {
            let (first, last) = span
            guard last > first + 1 else { continue }
            var farthest = first
            var distance = 0.0
            for index in (first + 1)..<last {
                let d = Double(
                    segmentDistance(points[index].cgPoint, points[first].cgPoint, points[last].cgPoint))
                if d > distance {
                    distance = d
                    farthest = index
                }
            }
            guard distance > tolerance else { continue }
            keep[farthest] = true
            spans.append((first, farthest))
            spans.append((farthest, last))
        }
        return points.indices.filter { keep[$0] }.map { points[$0] }
    }

    /// A smooth curve through every point (Catmull-Rom, as cubic Béziers). One point is a dot: a line too short to
    /// see that the caps round or square off.
    static func path(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 1 else {
            path.addLine(to: CGPoint(x: first.x + 0.01, y: first.y))
            return path
        }
        guard points.count > 2 else {
            path.addLine(to: points[1])
            return path
        }
        for index in 0..<(points.count - 1) {
            let before = points[max(index - 1, 0)]
            let from = points[index]
            let to = points[index + 1]
            let after = points[min(index + 2, points.count - 1)]
            let c1 = CGPoint(x: from.x + (to.x - before.x) / 6, y: from.y + (to.y - before.y) / 6)
            let c2 = CGPoint(x: to.x - (after.x - from.x) / 6, y: to.y - (after.y - from.y) / 6)
            path.addCurve(to: to, control1: c1, control2: c2)
        }
        return path
    }

    /// What a stroke covers in image pixels: its smoothed curve, grown by half its line width. A marker's square
    /// ends reach a little further, by up to half the width again along the line.
    static func bounds(of stroke: Stroke, shortSide: Double) -> CGRect {
        guard !stroke.points.isEmpty else { return .null }
        let half = CGFloat(lineWidth(stroke.kind, width: stroke.width, shortSide: shortSide)) / 2
        let grow = stroke.kind == .marker ? half * 2.squareRoot() : half
        return path(stroke.points.map(\.cgPoint)).boundingBoxOfPath.insetBy(dx: -grow, dy: -grow)
    }

    /// Whether `point` is on the stroke, or within `reach` image pixels of its edge.
    static func touches(_ stroke: Stroke, at point: PixelPoint, reach: Double, shortSide: Double) -> Bool {
        let half = lineWidth(stroke.kind, width: stroke.width, shortSide: shortSide) / 2
        return Double(distance(from: point.cgPoint, to: stroke.points.map(\.cgPoint))) <= half + reach
    }

    /// How far `point` is from the line through `points`.
    static func distance(from point: CGPoint, to points: [CGPoint]) -> CGFloat {
        guard let first = points.first else { return .infinity }
        guard points.count > 1 else { return hypot(point.x - first.x, point.y - first.y) }
        return zip(points, points.dropFirst()).map { segmentDistance(point, $0, $1) }.min() ?? .infinity
    }

    private static func segmentDistance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared, 0), 1)
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }
}

extension Stroke {
    /// The stroke shifted by `delta` image pixels.
    func moved(by delta: CGSize) -> Stroke {
        var moved = self
        moved.points = points.map { PixelPoint(x: $0.x + Double(delta.width), y: $0.y + Double(delta.height)) }
        return moved
    }
}
