import SwiftUI

/// Shott's hand-drawn line art. `design/doodles/doodles.py` draws every image, and each takes the ink it is given.
struct Doodle: View {
    enum Name: String {
        case shot, camera, sparkle, clipboard
        case cameraBold = "camera-bold"
        case plantFrame = "plant-frame"
        case folderLeaves = "folder-leaves"
    }

    let name: Name
    var size: CGFloat

    init(_ name: Name, size: CGFloat) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image("Doodles/\(name.rawValue)")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The check from the Copied confirmation. It is a shape, not an image, so it can draw itself with `trim`,
/// and so the editor needs nothing from the asset catalog.
struct DoodleCheck: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 120
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + (x - 60) * scale, y: rect.midY + (y - 60) * scale)
        }
        var path = Path()
        path.move(to: point(66, 13))
        path.addCurve(to: point(107, 57), control1: point(91, 13), control2: point(109, 33))
        path.addCurve(to: point(62, 107), control1: point(105, 86), control2: point(88, 109))
        path.addCurve(to: point(14, 63), control1: point(35, 106), control2: point(12, 89))
        path.addCurve(to: point(57, 15), control1: point(15, 37), control2: point(31, 17))
        path.addCurve(to: point(78, 16), control1: point(64, 13), control2: point(72, 13))
        path.move(to: point(38, 62))
        path.addQuadCurve(to: point(54, 79), control: point(45, 68))
        path.addQuadCurve(to: point(85, 41), control: point(66, 60))
        return path
    }
}

/// A four-point sparkle outline, for the places an image cannot go.
struct DoodleSparkle: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        for step in 0...8 {
            let angle = -CGFloat.pi / 2 + CGFloat(step) * .pi / 4
            let reach = step.isMultiple(of: 2) ? radius : radius * 0.2
            let next = CGPoint(x: center.x + reach * cos(angle), y: center.y + reach * sin(angle))
            if step == 0 { path.move(to: next) } else { path.addLine(to: next) }
        }
        return path
    }
}

extension View {
    /// A card at the one card radius. Neutral by default, or on a pastel.
    func card(_ color: Color = Theme.surface) -> some View {
        background(color, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}

struct PressScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
