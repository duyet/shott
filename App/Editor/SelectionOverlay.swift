import SwiftUI

/// Sits on the image with no panel open, and in Redact and Text. A drag draws a box: it hides that area, or in Text
/// reads it. A tap picks a box. The picked box moves with a drag from inside and resizes from its corners.
struct SelectionOverlay: View {
    let model: EditorModel
    let displaySize: CGSize
    /// Where the cropped screenshot sits in the render. It is inset when a backdrop shows around it.
    let imageFrame: CGRect
    /// The canvas zoom. This view is scaled by it, so touch distances divide by it to stay the same on screen.
    let zoom: CGFloat
    /// A pinch or a two-finger pan is running. A box being drawn is dropped, so neither leaves one behind.
    let hasSecondFinger: Bool

    @State private var action: Action?
    /// Touched only on the main actor. A class so the hold's delay can finish without capturing this view.
    @State private var hold = Hold()

    @MainActor
    private final class Hold {
        var didHold = false
        var moved = false
        var task: Task<Void, Never>?
    }

    private enum Action: Equatable {
        case draw(start: CGPoint, end: CGPoint)
        /// `began` once the finger has moved past the tap slop. A tap on the picked box changes nothing.
        case reshape(handle: CropHandle, start: CGRect, began: Bool)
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
                .accessibilityLabel(
                    isReading
                        ? "Drag to read an area"
                        : "Drag to hide an area, or hold a word to copy it"
                )
                .accessibilityIdentifier("editor.selection")

            if !isReading { accessibleBoxes }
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
        .onChange(of: hasSecondFinger) { _, has in
            guard has else { return }
            cancelHold()
            switch action {
            case .draw?:
                action = .cancelled
            case .reshape(_, _, let began)?:
                if began { Task { await model.finishReshape() } }
                action = .cancelled
            default:
                break
            }
        }
    }

    // MARK: VoiceOver

    /// One element per box, so VoiceOver can pick, move, resize and delete it without a drag. A swipe up or down
    /// grows or shrinks the box, and the actions move it.
    private var accessibleBoxes: some View {
        let redactions = model.document.redactions
        return ForEach(Array(redactions.enumerated()), id: \.element.id) { index, redaction in
            accessibleBox(redaction, index: index, count: redactions.count)
        }
    }

    private func accessibleBox(_ redaction: Redaction, index: Int, count: Int) -> some View {
        let frame: CGRect = displayFrame(of: redaction.rect)
        let traits: AccessibilityTraits =
            redaction.id == model.selectedRedactionID ? [.isButton, .isSelected] : .isButton
        let label: String = "Hidden area \(index + 1) of \(count)"
        let value: String = "\(redaction.style.title), \(redaction.rect.width) by \(redaction.rect.height) pixels"
        return Color.clear
            .frame(width: max(frame.width, 1), height: max(frame.height, 1))
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityHint("Swipe up or down to make it bigger or smaller")
            .accessibilityAddTraits(traits)
            .accessibilityAction { _ = select(redaction) }
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: nudge(redaction, handle: .bottomTrailing, sign: 1)
                case .decrement: nudge(redaction, handle: .bottomTrailing, sign: -1)
                @unknown default: break
                }
            }
            .accessibilityDirectionActions { step in
                nudge(redaction, handle: .move, dx: step.width, dy: step.height)
            }
            .accessibilityAction(named: "Delete") {
                guard select(redaction) else { return }
                model.deleteSelectedRedaction()
                AccessibilityNotification.Announcement("Hidden area deleted").post()
            }
            .accessibilityIdentifier("editor.box.\(index)")
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
    }

    /// Picks the box. A box under another one cannot be picked from its center, and then nothing moves.
    @discardableResult
    private func select(_ redaction: Redaction) -> Bool {
        let rect = redaction.rect.cgRect
        model.selectRedaction(at: CGPoint(x: rect.midX, y: rect.midY))
        return model.selectedRedactionID == redaction.id
    }

    /// Moves a box one step (1/20 of the picture's long side), or with a corner handle grows or shrinks it. One call
    /// is one undo step.
    private func nudge(
        _ redaction: Redaction, handle: CropHandle, dx: CGFloat = 0, dy: CGFloat = 0, sign: CGFloat = 0
    ) {
        guard select(redaction) else { return }
        let step = max(CGFloat(max(crop.width, crop.height)) / 20, 4)
        let translation =
            handle == .move
            ? CGSize(width: dx * step, height: dy * step) : CGSize(width: sign * step, height: sign * step)
        let rect = CropGeometry.adjust(
            redaction.rect.cgRect, handle: handle, by: translation, ratio: nil, bounds: crop.cgRect,
            minSide: CGFloat(2 * SelectionGeometry.minimumSide))
        model.beginReshape()
        model.reshapeSelectedRedaction(CropGeometry.pixelRect(rect))
        Task { await model.finishReshape() }
    }

    /// A still press copies the words under the finger. Moving past a few points is a drag, so the two never both run.
    /// Never while a second finger is down, or after one cancelled the gesture: a still finger of a pinch is no hold.
    private func armHold(at start: CGPoint) {
        guard hold.task == nil, !hold.moved, !hold.didHold, !hasSecondFinger, action != Action.cancelled else { return }
        let point = SelectionGeometry.pixelPoint(local(start), displaySize: imageFrame.size, crop: crop)
        // A press on a handle resizes; finishReshape re-reads the words when it ends, so no hold copies here.
        if case .reshape? = action { return }
        let model = model
        let hold = hold
        hold.task = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            hold.didHold = true
            await model.copyText(at: point)
        }
    }

    private func cancelHold() {
        hold.task?.cancel()
        hold.task = nil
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
                    style: StrokeStyle(
                        lineWidth: (isSelected ? 2 : 1.5) / zoom, dash: isSelected ? [] : [5 / zoom, 4 / zoom])
                )
                .shadow(color: .black.opacity(0.35), radius: 1)
            if isSelected {
                ForEach(CropHandle.corners) { handle in
                    Circle()
                        .fill(.white)
                        .overlay { Circle().strokeBorder(Theme.accent, lineWidth: 2 / zoom) }
                        .frame(width: 12 / zoom, height: 12 / zoom)
                        .shadow(color: .black.opacity(0.25), radius: 1.5)
                        .position(handle.point(in: CGRect(origin: .zero, size: frame.size)))
                }
            }
        }
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
        .allowsHitTesting(false)
    }

    private func marquee(_ frame: CGRect) -> some View {
        Rectangle()
            .fill(Theme.accent.opacity(0.18))
            .overlay { Rectangle().strokeBorder(Theme.accent, lineWidth: 1.5 / zoom) }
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
                SelectionGeometry.corner(near: point, of: frame, reach: Self.cornerReach / zoom)
                ?? (frame.insetBy(dx: -6 / zoom, dy: -6 / zoom).contains(point) ? .move : nil)
            if let handle { return .reshape(handle: handle, start: selected.rect.cgRect, began: false) }
        }
        return .draw(start: point, end: point)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let distance = hypot(value.translation.width, value.translation.height)
                if distance * zoom > 12 {
                    cancelHold()
                    hold.moved = true
                }
                if !hold.didHold {
                    let current = action ?? begin(at: value.startLocation)
                    switch current {
                    case .draw(let start, _):
                        action = .draw(start: start, end: value.location)
                    case .reshape(let handle, let start, let began):
                        if !began && SelectionGeometry.isTap(value.translation, zoom: zoom) {
                            action = current
                            break
                        }
                        if !began { model.beginReshape() }
                        action = .reshape(handle: handle, start: start, began: true)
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
                armHold(at: value.startLocation)
            }
            .onEnded { value in
                let wasHold = hold.didHold
                hold.didHold = false
                hold.moved = false
                if wasHold {
                    hold.task = nil
                    action = nil
                    return
                }
                cancelHold()
                guard let finished = action else { return }
                action = nil
                switch finished {
                case .reshape(_, _, let began):
                    if began { Task { await model.finishReshape() } }
                case .draw(let start, _):
                    let crop = self.crop
                    let rect =
                        SelectionGeometry.isTap(value.translation, zoom: zoom)
                        ? nil
                        : SelectionGeometry.pixelRect(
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
