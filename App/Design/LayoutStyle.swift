import SwiftUI

/// How a screen arranges itself for the space it has. Views read it from `\.layoutStyle`, never the size classes
/// themselves, so the rules for iPhone upright, iPhone on its side and iPad live here.
enum LayoutStyle: Equatable {
    /// iPhone upright, or a narrow iPad window: bars above and below the image, panels in a sheet under it.
    case stacked
    /// Compact height, an iPhone on its side: the bars become rails at the sides and a panel opens beside the image,
    /// so the image keeps the short height.
    case rail
    /// A regular iPad window: the bars stay above and below the image, and a panel opens in a column beside it.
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

    /// Panels open in a column beside the image. A sheet would cover it: full height on a phone on its side, and
    /// centered over the image on iPad.
    var panelsBeside: Bool { self != .stacked }

    /// Home's column never grows wider than this, so its cards keep their phone shape on iPad and on a phone on its
    /// side.
    static let readableWidth: CGFloat = 640
    /// The editor's bar keeps its tools and Copy close together on a wide screen.
    static let barWidth: CGFloat = 440
    /// A panel beside the image is about as wide as an upright phone, the width the panels are drawn for.
    static let panelWidth: CGFloat = 360
}

extension EnvironmentValues {
    var layoutStyle: LayoutStyle { LayoutStyle(horizontal: horizontalSizeClass, vertical: verticalSizeClass) }
}
