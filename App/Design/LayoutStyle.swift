import CoreGraphics
import SwiftUI
import UIKit

/// How a screen arranges itself. `stacked` is a tall narrow window (a phone upright, a narrow iPad pane). `rail` is a
/// window wider than it is tall, when the side chrome fits (a phone or iPad on its side, a short Stage Manager
/// window). `wide` is a tall iPad window: the same bottom dock as `stacked`, centered and kept to `barWidth`.
enum LayoutStyle: Equatable {
    case stacked
    case rail
    case wide

    static let readableWidth: CGFloat = 640
    static let barWidth: CGFloat = 440
    /// The tray beside the tools on its side: about as wide as it is on an upright phone, the width its rows are
    /// drawn for. A narrow window gets less (`LayoutChrome.trayWidth`).
    static let trayWidth: CGFloat = 344
}

/// The chrome for one window size. Rotation and a resize both arrive as a new size, so this is the one rule for
/// iPhone, iPad, Split View and Stage Manager. Views read `\.layoutStyle` and keep their own `LayoutChrome` from
/// `fitting`; nothing reads the size classes.
struct LayoutChrome: Equatable {
    var style: LayoutStyle
    /// Max width of the bottom dock and the action row.
    var dockWidth: CGFloat
    /// Width of the tray beside the tools when `style` is `.rail`.
    var trayWidth: CGFloat
    /// Home's column. A phone stays at `readableWidth`. An iPad grows with the window, up to 960.
    var columnWidth: CGFloat

    /// Shown for the first layout pass, before the window reports a size. A phone upright.
    static let untilMeasured = LayoutChrome(
        style: .stacked, dockWidth: LayoutStyle.barWidth, trayWidth: LayoutStyle.trayWidth,
        columnWidth: LayoutStyle.readableWidth)

    /// The action column is 68 points and the tool column is 56 (`EditorView`). Below this width they cannot sit
    /// beside the picture, so a wide-but-tiny window keeps the bottom dock.
    private static let railMinWidth: CGFloat = 480
    private static let wideMinWidth: CGFloat = 700
    private static let columnMax: CGFloat = 960
    private static let sideChrome: CGFloat = 68 + 56 + 16

    static func fitting(_ size: CGSize) -> LayoutChrome {
        let width = size.width
        let height = size.height
        let style: LayoutStyle
        if width > height, width >= railMinWidth {
            style = .rail
        } else if width >= wideMinWidth {
            style = .wide
        } else {
            style = .stacked
        }
        let tray = min(LayoutStyle.trayWidth, max(180, width - sideChrome))
        let dock = min(LayoutStyle.barWidth, max(200, width - 32))
        // A short window (a phone on its side) keeps the 640 point column. A tall one, an iPad upright or on its
        // side, grows with the window so Home is not a phone column in a large screen.
        let column =
            width >= wideMinWidth && height >= wideMinWidth
            ? min(columnMax, max(LayoutStyle.readableWidth, width - 48))
            : LayoutStyle.readableWidth
        return LayoutChrome(style: style, dockWidth: dock, trayWidth: tray, columnWidth: column)
    }
}

/// Reports the window bounds, which a turn or a resize changes and the keyboard does not. `UIApplication.shared` is
/// unavailable in the share extension, so this reads the view's own window. The first pass stays `untilMeasured`.
struct WindowChromeReader: UIViewRepresentable {
    var onChange: (CGSize) -> Void

    func makeUIView(context: Context) -> WindowChromeView {
        let view = WindowChromeView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: WindowChromeView, context: Context) {
        view.onChange = onChange
    }
}

final class WindowChromeView: UIView {
    var onChange: ((CGSize) -> Void)?
    private var last = CGSize.zero

    override func didMoveToWindow() {
        super.didMoveToWindow()
        report()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        report()
    }

    private func report() {
        guard let size = window?.bounds.size, size.width > 1, size.height > 1, size != last else { return }
        last = size
        onChange?(size)
    }
}

private struct LayoutStyleKey: EnvironmentKey {
    static let defaultValue = LayoutStyle.stacked
}

extension EnvironmentValues {
    var layoutStyle: LayoutStyle {
        get { self[LayoutStyleKey.self] }
        set { self[LayoutStyleKey.self] = newValue }
    }
}
