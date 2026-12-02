import SwiftUI

/// Sits on the image with no panel open, and in Redact and Text. A drag draws a box: it hides that area, or in Text
/// reads it. A tap picks a box. The picked box moves with a drag from inside and resizes from its corners.
struct SelectionOverlay: View {
    let model: EditorModel
    /// The size the render is drawn at.
    let displaySize: CGSize
    /// Where the cropped screenshot sits in the render. It is inset when a backdrop shows around it.
    let imageFrame: CGRect
    /// A pinch is running. A box being drawn is dropped, so a pinch never leaves one behind.
    let isPinching: Bool

    @State private var action: Action?

    private enum Action: Equatable {
        case draw(start: CGPoint, end: CGPoint)
        case reshape(handle: CropHandle, start: CGRect)
        case cancelled
    }

    /// Corners grab within this many points, so a small box still has a usable handle.
    private static let cornerReach: CGFloat = 22

    private var crop: PixelRect { Layout.effectiveCrop(model.document) }
    private var isReading: Bool { model.panel == .text }
    /// With no panel open, only the picked box shows an outline. The render already shows what each box hides.
    private var showsAllOutlines: Bool { model.panel == .redact }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(Rectangle())
                .accessibilityElement()
                .accessibilityLabel(isReading ? "Drag to read an area" : "Drag to hide an area")
                .accessibilityIdentifier("editor.selection")

            if !isReading {
                ForEach(model.document.redactions) { redaction in
                    let isSelected = redaction.id == model.selectedRedactionID
                    if isSelected || showsAllOutlines {
                        outline(displayFrame(of: redaction.rect), isSelected: isSelected)
                    }
                }
            }
            if case .draw(let start, let end)? = action {
                marquee(span(start, end))
            }
            if let pending = model.pendingSelection {
                let frame = displayFrame(of: pending)
                marquee(frame)
                ProgressView()
                    .controlSize(.large)
                    .position(x: frame.midX, y: frame.midY)
            }
        }
        .frame(width: displaySize.width, height: displaySize.height, alignment: .topLeading)
        .gesture(drag)
        .allowsHitTesting(model.pendingSelection == nil)
        .sensoryFeedback(.impact(weight: .light), trigger: action == nil)
        .onChange(of: isPinching) { _, pinching in
            if pinching, case .draw? = action { action = .cancelled }
        }
    }

    // MARK: Geometry

    private func displayFrame(of rect: PixelRect) -> CGRect {
        SelectionGeometry.displayRect(rect, displaySize: imageFrame.size, crop: crop)
            .offsetBy(dx: imageFrame.minX, dy: imageFrame.minY)
    }

    private func local(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - imageFrame.minX, y: point.y - imageFrame.minY)
    }

    private func span(_ start: CGPoint, _ end: CGPoint) -> CGRect {
        CGRect(
            x: min(start.x, end.x), y: min(start.y, end.y), width: abs(start.x - end.x), height: abs(start.y - end.y)
        )
        .intersection(imageFrame)
    }

    // MARK: Drawing

    private func outline(_ frame: CGRect, isSelected: Bool) -> some View {
        ZStack {
            Rectangle()
                .strokeBorder(
                    isSelected ? Theme.accent : Color.white.opacity(0.9),
                    style: StrokeStyle(lineWidth: isSelected ? 2 : 1.5, dash: isSelected ? [] : [5, 4])
                )
                .shadow(color: .black.opacity(0.35), radius: 1)
            if isSelected {
                ForEach([CropHandle.topLeading, .topTrailing, .bottomLeading, .bottomTrailing]) { handle in
                    Circle()
                        .fill(.white)
                        .overlay { Circle().strokeBorder(Theme.accent, lineWidth: 2) }
                        .frame(width: 12, height: 12)
                        .shadow(color: .black.opacity(0.25), radius: 1.5)
                        .position(knob(handle, in: CGRect(origin: .zero, size: frame.size)))
                }
            }
        }
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
        .allowsHitTesting(false)
    }

    private func knob(_ handle: CropHandle, in rect: CGRect) -> CGPoint {
        switch handle {
        case .topLeading: CGPoint(x: rect.minX, y: rect.minY)
        case .topTrailing: CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomLeading: CGPoint(x: rect.minX, y: rect.maxY)
        case .bottomTrailing, .move: CGPoint(x: rect.maxX, y: rect.maxY)
        }
    }

    private func marquee(_ frame: CGRect) -> some View {
        Rectangle()
            .fill(Theme.accent.opacity(0.18))
            .overlay { Rectangle().strokeBorder(Theme.accent, lineWidth: 1.5) }
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
    }

    // MARK: Gesture

    /// A press on the picked box moves it, a press on one of its corners resizes it, and anything else draws.
    private func begin(at point: CGPoint) -> Action {
        if !isReading, let selected = model.selectedRedaction {
            let frame = displayFrame(of: selected.rect)
            let handle: CropHandle? =
                SelectionGeometry.corner(near: point, of: frame, reach: Self.cornerReach)
                ?? (frame.insetBy(dx: -6, dy: -6).contains(point) ? .move : nil)
            if let handle {
                model.beginGesture()
                return .reshape(handle: handle, start: selected.rect.cgRect)
            }
        }
        return .draw(start: point, end: point)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let current = action ?? begin(at: value.startLocation)
                switch current {
                case .draw(let start, _):
                    action = .draw(start: start, end: value.location)
                case .reshape(let handle, let start):
                    action = current
                    let k = imageFrame.width / CGFloat(max(crop.width, 1))
                    let rect = CropGeometry.adjust(
                        start, handle: handle,
                        by: CGSize(width: value.translation.width / k, height: value.translation.height / k),
                        ratio: nil, bounds: crop.cgRect, minSide: CGFloat(2 * SelectionGeometry.minimumSide))
                    model.reshapeSelectedRedaction(CropGeometry.pixelRect(rect))
                case .cancelled:
                    action = current
                }
            }
            .onEnded { value in
                guard let finished = action else { return }
                action = nil
                switch finished {
                case .reshape:
                    Task { await model.finishReshape() }
                case .draw(let start, _):
                    let crop = self.crop
                    let rect = SelectionGeometry.pixelRect(
                        from: local(start), to: local(value.location), displaySize: imageFrame.size, crop: crop)
                    guard let rect else {
                        if !isReading {
                            let point = SelectionGeometry.pixelPoint(
                                local(value.location), displaySize: imageFrame.size, crop: crop)
                            model.selectRedaction(at: point)
                        }
                        return
                    }
                    Task {
                        if isReading {
                            await model.recognize(rect)
                        } else {
                            await model.redact(rect)
                        }
                    }
                case .cancelled:
                    break
                }
            }
    }
}
