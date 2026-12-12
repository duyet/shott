import SwiftUI

/// How a screen arranges itself for the space it has. Views read it from `\.layoutStyle`, never the size classes
/// themselves, so the rules for iPhone upright, iPhone on its side and iPad live here.
enum LayoutStyle: Equatable {
    case stacked
    case rail
    case wide

    init(horizontal: UserInterfaceSizeClass?, vertical: UserInterfaceSizeClass?) {
        // Vertical first: a Pro Max phone on its side reports a regular width.
        if vertical == .compact {
            self = .rail
        } else if horizontal == .regular {
            self = .wide
        } else {
            self = .stacked
        }
    }

    static let readableWidth: CGFloat = 640
    static let barWidth: CGFloat = 440
    /// The tray beside the tools on a phone on its side: about as wide as it is on an upright phone, the width its
    /// rows are drawn for.
    static let trayWidth: CGFloat = 344
}

extension EnvironmentValues {
    var layoutStyle: LayoutStyle { LayoutStyle(horizontal: horizontalSizeClass, vertical: verticalSizeClass) }
}
