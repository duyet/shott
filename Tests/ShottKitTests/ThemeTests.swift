import SwiftUI
import Testing
import UIKit
@testable import Shott

@MainActor
struct ThemeTests {
    /// A switch's knob is white. Settings tinted its switches with the ink, which is near white in dark mode: a
    /// switch that was on showed a white knob on a white track.
    @Test func aSwitchThatIsOnShowsItsKnobInBothAppearances() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let track = luminance(UIColor(Theme.switchOn).resolvedColor(with: traits))
            let contrast = 1.05 / (track + 0.05)
            #expect(contrast > 2, "The knob on the track has a contrast of \(contrast)")
        }
    }

    /// WCAG relative luminance.
    private func luminance(_ color: UIColor) -> Double {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        func linear(_ value: CGFloat) -> Double {
            let v = Double(value)
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}
