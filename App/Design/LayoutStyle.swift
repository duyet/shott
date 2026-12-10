import SwiftUI

/// How a screen arranges itself for the space it has. Views read it from `\.layoutStyle`, never the size classes
/// themselves, so the rules for iPhone upright, iPhone on its side and iPad live here.
enum LayoutStyle: Equatable {
    /// iPhone upright, or a narrow iPad window: the action row under the image, and the dock over its lower part.
    case stacked
    /// Compact height, an iPhone on its side: the action row becomes a column at the trailing edge, and the dock's
    /// tools run down that edge with the tray beside them, so the image keeps the short height.
    case rail
    /// A regular iPad window: as `stacked`, with the dock and the action row held to `barWidth` and centered.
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

    /// Home's column never grows wider than this, so its cards keep their phone shape on iPad and on a phone on its
    /// side.
    static let readableWidth: CGFloat = 640
    /// The editor's dock and action row keep their controls close together on a wide screen.
    static let barWidth: CGFloat = 440
    /// The tray beside the tools on a phone on its side: about as wide as it is on an upright phone, the width its
    /// rows are drawn for.
    static let trayWidth: CGFloat = 344
}

extension EnvironmentValues {
    var layoutStyle: LayoutStyle { LayoutStyle(horizontal: horizontalSizeClass, vertical: verticalSizeClass) }
}
