import CoreGraphics

/// Where a shape added from a button goes when its default place is already taken. A shape added exactly over
/// another hides it, so the user sees one where there are two. The new one steps down and to the right until it no
/// longer covers the other, so the pile of shapes can be told apart and picked one by one.
enum Stagger {
    /// How far each step moves, as a share of the crop's short side.
    static let stepShare = 0.04

    /// One step in pixels: 4% of the crop's short side, never under 1 px.
    static func step(in crop: CGRect) -> Double {
        max(1, stepShare * min(crop.width, crop.height))
    }

    /// The offset to move `shape` by, down and to the right in whole steps from none. It is the first one `isTaken`
    /// does not refuse. When one more step would take `shape` out of `crop`, it stops at the last step that fits, so
    /// the shape stays whole inside the crop and may then sit over another one: it is better to keep it on the picture.
    static func offset(of shape: CGRect, in crop: CGRect, step: Double, isTaken: (CGSize) -> Bool) -> CGSize {
        var shift = CGSize.zero
        while isTaken(shift) {
            let next = CGSize(width: shift.width + step, height: shift.height + step)
            guard crop.contains(shape.offsetBy(dx: next.width, dy: next.height)) else { break }
            shift = next
        }
        return shift
    }
}
