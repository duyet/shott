import CoreGraphics

/// The shape of an arrow, in whatever space its points are in. Kept free of drawing so it can be tested directly.
enum ArrowGeometry {
    /// The thinnest and the thickest line, as shares of the picture's short side.
    static let widthRange: ClosedRange<Double> = 0.008...0.045
    /// An arrow shorter than this many image pixels is a slip of the finger.
    static let minimumLength: Double = 16

    /// The V of a line arrow, and the head and shaft of a bold one, as multiples of the line width.
    static let wingLength: CGFloat = 2.8
    static let wingHalfWidth: CGFloat = 1.7
    static let headLength: CGFloat = 3.4
    static let headHalfWidth: CGFloat = 1.9
    static let neckHalfWidth: CGFloat = 0.55

    /// The line width in image pixels for a 0...1 width, so an arrow keeps its weight on any size of picture.
    static func lineWidth(_ width: Double, shortSide: Double) -> Double {
        let share = widthRange.lowerBound + min(max(width, 0), 1) * (widthRange.upperBound - widthRange.lowerBound)
        return max(share * shortSide, 1)
    }

    /// A quadratic curve from `start` to `end` that passes through `through` at its middle.
    struct Curve: Equatable {
        var start: CGPoint
        var through: CGPoint
        var end: CGPoint

        /// The Bézier control point that puts the middle of the curve on `through`.
        var bezierControl: CGPoint {
            CGPoint(x: 2 * through.x - (start.x + end.x) / 2, y: 2 * through.y - (start.y + end.y) / 2)
        }

        func point(at t: CGFloat) -> CGPoint {
            let c = bezierControl
            let u = 1 - t
            return CGPoint(
                x: u * u * start.x + 2 * u * t * c.x + t * t * end.x,
                y: u * u * start.y + 2 * u * t * c.y + t * t * end.y)
        }

        /// The curve as a run of points, start and end included.
        func samples(_ count: Int = 48) -> [CGPoint] {
            (0...count).map { point(at: CGFloat($0) / CGFloat(count)) }
        }
    }

    /// An arrowhead: the tip, the two back corners, and the middle of its back edge.
    struct Head: Equatable {
        var tip: CGPoint
        var left: CGPoint
        var right: CGPoint
        var base: CGPoint
    }

    /// What to draw: a path, whether it is a closed shape to fill, the width to stroke it with, and the line width
    /// it was built for (an arrow too short for its width is built thinner).
    struct Shape {
        var path: CGPath
        var isClosed: Bool
        var strokeWidth: CGFloat
        var width: CGFloat
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(b.x - a.x, b.y - a.y) }

    static func length(_ points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
    }

    /// `points` cut `distance` short of its end, measured along the line. The last point is where the cut falls.
    static func trimmed(_ points: [CGPoint], fromEnd distance: CGFloat) -> [CGPoint] {
        let keep = length(points) - distance
        guard keep > 0, points.count > 1 else { return Array(points.prefix(1)) }
        var result = [points[0]]
        var run: CGFloat = 0
        for index in 1..<points.count {
            let a = points[index - 1]
            let b = points[index]
            let step = self.distance(a, b)
            if run + step >= keep {
                let f = step > 0 ? (keep - run) / step : 0
                result.append(CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f))
                return result
            }
            run += step
            result.append(b)
        }
        return result
    }

    /// A head with its tip on the end of `points`. It points along the chord from where the line is `length` back,
    /// so on a bend it follows the curve.
    static func head(endOf points: [CGPoint], length: CGFloat, halfWidth: CGFloat) -> Head {
        let tip = points.last ?? .zero
        let back = trimmed(points, fromEnd: length).last ?? tip
        var dx = tip.x - back.x
        var dy = tip.y - back.y
        let reach = hypot(dx, dy)
        if reach < 0.0001 {
            dx = 1
            dy = 0
        } else {
            dx /= reach
            dy /= reach
        }
        let base = CGPoint(x: tip.x - dx * length, y: tip.y - dy * length)
        return Head(
            tip: tip,
            left: CGPoint(x: base.x - dy * halfWidth, y: base.y + dx * halfWidth),
            right: CGPoint(x: base.x + dy * halfWidth, y: base.y - dx * halfWidth),
            base: base)
    }

    /// The path of an arrow. Nil when the arrow has no length. Every size follows the line width, and the width
    /// gives way on an arrow too short to carry it.
    static func shape(_ style: ArrowStyle, curve: Curve, lineWidth: CGFloat) -> Shape? {
        let points = curve.samples()
        let total = length(points)
        guard total > 0.5, lineWidth > 0 else { return nil }
        let width = min(lineWidth, total / 5)
        switch style {
        case .line, .double:
            let path = CGMutablePath()
            path.addLines(between: points)
            addWings(to: path, endOf: points, width: width)
            if style == .double { addWings(to: path, endOf: points.reversed(), width: width) }
            return Shape(path: path, isClosed: false, strokeWidth: width, width: width)
        case .bold:
            let path = silhouette(points, width: width, tailHalfWidth: 0.14)
            return Shape(path: path, isClosed: true, strokeWidth: width * 0.3, width: width)
        case .outline:
            let path = silhouette(points, width: width, tailHalfWidth: 0.32)
            return Shape(path: path, isClosed: true, strokeWidth: width * 0.28, width: width)
        }
    }

    private static func addWings(to path: CGMutablePath, endOf points: [CGPoint], width: CGFloat) {
        let wings = head(endOf: points, length: width * wingLength, halfWidth: width * wingHalfWidth)
        path.addLines(between: [wings.left, wings.tip, wings.right])
    }

    /// The outline of a bold arrow: a shaft that widens from the tail to the neck, then a triangular head.
    private static func silhouette(_ points: [CGPoint], width: CGFloat, tailHalfWidth: CGFloat) -> CGPath {
        let cap = head(endOf: points, length: width * headLength, halfWidth: width * headHalfWidth)
        let shaft = trimmed(points, fromEnd: width * headLength)
        let shaftLength = max(length(shaft), 0.0001)
        var left: [CGPoint] = []
        var right: [CGPoint] = []
        var run: CGFloat = 0
        for index in shaft.indices {
            if index > 0 { run += distance(shaft[index - 1], shaft[index]) }
            let a = shaft[max(index - 1, 0)]
            let b = shaft[min(index + 1, shaft.count - 1)]
            let reach = distance(a, b)
            // A one-point shaft has no direction of its own, so it takes the head's.
            let tx = reach > 0.0001 ? (b.x - a.x) / reach : (cap.tip.x - cap.base.x) / (width * headLength)
            let ty = reach > 0.0001 ? (b.y - a.y) / reach : (cap.tip.y - cap.base.y) / (width * headLength)
            let half = width * (tailHalfWidth + (neckHalfWidth - tailHalfWidth) * run / shaftLength)
            let point = shaft[index]
            left.append(CGPoint(x: point.x - ty * half, y: point.y + tx * half))
            right.append(CGPoint(x: point.x + ty * half, y: point.y - tx * half))
        }
        let path = CGMutablePath()
        path.addLines(between: left + [cap.left, cap.tip, cap.right] + right.reversed())
        path.closeSubpath()
        return path
    }

    /// Where `point` lands when the line from `a` to `b` becomes the line from `a2` to `b2`. It turns and
    /// stretches with the line, so a bend keeps its shape when an end moves and a straight arrow stays straight.
    static func carried(_ point: CGPoint, from a: CGPoint, _ b: CGPoint, to a2: CGPoint, _ b2: CGPoint) -> CGPoint {
        let vx = b.x - a.x
        let vy = b.y - a.y
        let squared = vx * vx + vy * vy
        guard squared > 0.0001 else { return CGPoint(x: (a2.x + b2.x) / 2, y: (a2.y + b2.y) / 2) }
        let px = point.x - a.x
        let py = point.y - a.y
        let along = (px * vx + py * vy) / squared
        let across = (py * vx - px * vy) / squared
        let wx = b2.x - a2.x
        let wy = b2.y - a2.y
        return CGPoint(x: a2.x + along * wx - across * wy, y: a2.y + along * wy + across * wx)
    }

    /// The distance from `point` to the line through `points`.
    static func distance(from point: CGPoint, to points: [CGPoint]) -> CGFloat {
        guard let first = points.first else { return .infinity }
        var best = distance(point, first)
        for (a, b) in zip(points, points.dropFirst()) {
            let vx = b.x - a.x
            let vy = b.y - a.y
            let squared = vx * vx + vy * vy
            let t = squared > 0 ? min(max(((point.x - a.x) * vx + (point.y - a.y) * vy) / squared, 0), 1) : 0
            best = min(best, distance(point, CGPoint(x: a.x + vx * t, y: a.y + vy * t)))
        }
        return best
    }
}

extension Arrow {
    var curve: ArrowGeometry.Curve {
        ArrowGeometry.Curve(start: start.cgPoint, through: control.cgPoint, end: end.cgPoint)
    }

    /// The length along the curve, in image pixels.
    var length: Double { Double(ArrowGeometry.length(curve.samples())) }

    /// The box around the curve itself, without the weight of the line.
    var bounds: CGRect {
        let points = curve.samples()
        let xs = points.map(\.x)
        let ys = points.map(\.y)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return .zero }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    func distance(to point: CGPoint) -> Double {
        Double(ArrowGeometry.distance(from: point, to: curve.samples()))
    }

    /// The whole arrow shifted by `delta`.
    func moved(by delta: CGSize) -> Arrow {
        func shift(_ point: PixelPoint) -> PixelPoint {
            PixelPoint(x: point.x + Double(delta.width), y: point.y + Double(delta.height))
        }
        var result = self
        result.start = shift(start)
        result.control = shift(control)
        result.end = shift(end)
        return result
    }

    /// The arrow with its start somewhere else. The middle follows, so the bend keeps its shape.
    func moving(start point: PixelPoint) -> Arrow {
        var result = self
        result.start = point
        result.control = PixelPoint(
            ArrowGeometry.carried(control.cgPoint, from: end.cgPoint, start.cgPoint, to: end.cgPoint, point.cgPoint))
        return result
    }

    /// The arrow with its end somewhere else. The middle follows, so the bend keeps its shape.
    func moving(end point: PixelPoint) -> Arrow {
        var result = self
        result.end = point
        result.control = PixelPoint(
            ArrowGeometry.carried(control.cgPoint, from: start.cgPoint, end.cgPoint, to: start.cgPoint, point.cgPoint))
        return result
    }
}
