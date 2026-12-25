import SwiftUI

struct SelectionOverlay: View {
    let model: EditorModel
    let displaySize: CGSize
    let imageFrame: CGRect
    let zoom: CGFloat
    /// A pinch or a two-finger pan is running. A box being drawn is dropped, so neither leaves one behind.
    let hasSecondFinger: Bool

    @State private var action: Action?
    /// Touched only on the main actor. A class so the hold's delay can finish without capturing this view.
    @State private var hold = Hold()
    /// The word the last tap hid, while it fades into its box. Kept here, so an overlay shown again later never
    /// replays an old fade.
    @State private var fading: EditorModel.WordFade?

    @MainActor
    private final class Hold {
        var didHold = false
        var moved = false
        var task: Task<Void, Never>?
    }

    private enum Action: Equatable {
        case draw(start: CGPoint, end: CGPoint)
        case reshape(handle: CropHandle, start: CGRect, began: Bool)
        case move(target: EditorModel.PictureMove, start: CGPoint, k: CGFloat, began: Bool, translation: CGSize)
        case cancelled
    }

    private static let cornerReach: CGFloat = 22

    private var crop: PixelRect { Layout.effectiveCrop(model.document.activeImage) }
    private var showsAllOutlines: Bool { model.panel == .redact }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(Rectangle())
                .accessibilityElement()
                .accessibilityLabel("Tap a word or drag over an area to hide it, or hold for a menu")
                .accessibilityAction(named: model.showsDock ? "Hide the tools" : "Show the tools") {
                    model.showsDock.toggle()
                }
                .accessibilityIdentifier("editor.selection")

            accessibleBoxes
            if let fading, model.document.activeImage.redactions.contains(where: { $0.id == fading.id }) {
                WordFadeView(frame: displayFrame(of: fading.rect))
                    .id(fading.id)
            }
            ForEach(model.document.activeImage.redactions) { redaction in
                let isSelected = redaction.id == model.selectedRedactionID
                if isSelected || showsAllOutlines {
                    outline(displayFrame(of: redaction.rect), isSelected: isSelected)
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
        .onChange(of: model.wordsHiddenByTap) { fading = model.wordFade }
        .onChange(of: hasSecondFinger) { _, has in
            guard has else { return }
            cancelHold()
            switch action {
            case .draw?:
                action = .cancelled
            case .reshape(_, _, let began)?:
                if began { Task { await model.finishReshape() } }
                action = .cancelled
            case .move(_, _, _, let began, _)?:
                if began { model.endGesture() }
                action = .cancelled
            default:
                break
            }
        }
    }

    // MARK: VoiceOver

    private var accessibleBoxes: some View {
        let redactions = model.document.activeImage.redactions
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

    /// A still press opens the hold menu at the finger. Moving past a few points is a drag, so the two never both run.
    /// Never while a second finger is down, or after one cancelled the gesture: a still finger of a pinch is no hold.
    private func armHold(at start: CGPoint) {
        guard hold.task == nil, !hold.moved, !hold.didHold, !hasSecondFinger, action != Action.cancelled else { return }
        let model = model
        let point = model.canvasPoint(
            ofActiveImagePoint: SelectionGeometry.pixelPoint(local(start), displaySize: imageFrame.size, crop: crop))
        if case .reshape? = action { return }
        let hold = hold
        hold.task = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            hold.didHold = true
            let imagePerPoint = Double(
                CGFloat(crop.width) / max(imageFrame.width, 0.0001) / max(zoom, 0.0001))
            let scale =
                Layout.composition(for: model.document).placement(of: model.document.activeImageID)?.scale ?? 1
            // Canvas pixels per screen point. The model divides by the scale again, including after the active
            // screenshot changes.
            model.openHoldMenu(atCanvas: point, pixelsPerPoint: imagePerPoint * scale)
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

    private func begin(at point: CGPoint) -> Action {
        if let selected = model.selectedRedaction {
            let frame = displayFrame(of: selected.rect)
            let handle: CropHandle? =
                SelectionGeometry.corner(near: point, of: frame, reach: Self.cornerReach / zoom)
                ?? (frame.insetBy(dx: -6 / zoom, dy: -6 / zoom).contains(point) ? .move : nil)
            if let handle { return .reshape(handle: handle, start: selected.rect.cgRect, began: false) }
        }
        if movesPicture, let target = pictureMove(at: point) {
            let layout = Layout.composition(for: model.document)
            let k = displaySize.width / CGFloat(max(layout.size.width, 1))
            return .move(target: target, start: point, k: k, began: false, translation: .zero)
        }
        return .draw(start: point, end: point)
    }

    /// At rest on a dressed picture a drag moves the picture. A drag on a mark keeps its meaning, and drawing a hide
    /// area is Hide's.
    private var movesPicture: Bool {
        model.panel == nil && !model.isCropping && model.selection == nil && zoom <= 1
            && model.document.backdrop != nil && model.holdMenu == nil
    }

    private func pictureMove(at point: CGPoint) -> EditorModel.PictureMove? {
        let layout = Layout.composition(for: model.document)
        let k = displaySize.width / CGFloat(max(layout.size.width, 1))
        let canvasPoint = CGPoint(x: point.x / k, y: point.y / k)
        guard !model.isMarkUnder(atCanvas: canvasPoint) else { return nil }
        return model.beginPictureMove(atCanvas: canvasPoint)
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
                    case .move(let target, let start, let k, let began, _):
                        let full = CGSize(
                            width: value.location.x - start.x, height: value.location.y - start.y)
                        // A short drag is a tap, so it picks or hides as before and moves nothing.
                        let next = began || !SelectionGeometry.isTap(full, zoom: zoom) ? full : .zero
                        if !began && next != .zero { model.beginGesture() }
                        action = .move(
                            target: target, start: start, k: k, began: began || next != .zero,
                            translation: next)
                        if began || next != .zero {
                            model.movePicture(
                                target, byCanvas: CGSize(width: next.width / k, height: next.height / k))
                        }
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
                        let point = SelectionGeometry.pixelPoint(
                            local(value.location), displaySize: imageFrame.size, crop: crop)
                        model.tapPicture(at: point)
                        return
                    }
                    Task { await model.redact(rect) }
                case .move(_, _, _, let began, _):
                    if began {
                        model.endGesture()
                    } else {
                        let point = SelectionGeometry.pixelPoint(
                            local(value.location), displaySize: imageFrame.size, crop: crop)
                        model.tapPicture(at: point)
                    }
                case .cancelled:
                    break
                }
            }
    }
}

/// A word a tap hid sinks into its box: a coral patch over the word settles onto it and fades while the render with
/// the box lands under it. It is one small view animated by SwiftUI, so no frame renders the picture. With Reduce
/// Motion it only fades.
private struct WordFadeView: View {
    let frame: CGRect

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSettled = false

    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Theme.accent.opacity(0.45))
            .frame(width: frame.width, height: frame.height)
            .scaleEffect(isSettled || reduceMotion ? 1 : 1.3)
            .opacity(isSettled ? 0 : 1)
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.4, bounce: 0.2)) {
                    isSettled = true
                }
            }
    }
}
