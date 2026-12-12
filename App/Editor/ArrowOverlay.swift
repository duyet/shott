import SwiftUI

struct ArrowOverlay: View {
    let model: EditorModel
    let displaySize: CGSize
    let imageFrame: CGRect
    let zoom: CGFloat
    /// A pinch or a two-finger pan is running. An arrow being drawn is dropped, so neither leaves one behind.
    let hasSecondFinger: Bool

    @State private var phase = Phase.idle
    /// A still press on an arrow with no panel open opens the hold menu there, as it does on bare picture.
    @State private var hold: Task<Void, Never>?
    @State private var didHold = false

    private enum Phase: Equatable {
        case idle
        case pressing
        case drawing(Arrow)
        case reshaping(Arrow)
        case cancelled
    }

    private enum Part: String, CaseIterable, Identifiable {
        case control, start, end

        var id: String { rawValue }
    }

    private static let handleReach: CGFloat = 22
    private static let shaftReach: CGFloat = 14

    private var crop: PixelRect { Layout.effectiveCrop(model.document.activeImage) }
    private var mapping: ImageMapping { ImageMapping(imageFrame: imageFrame, crop: crop) }
    private var scale: CGFloat { mapping.scale }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if model.panel == .arrow { drawingSurface }
            ForEach(model.document.activeImage.arrows) { arrow in
                shaft(arrow)
            }
            accessibleArrows
            if let selected = model.selectedArrow {
                ForEach(Part.allCases) { part in
                    handle(part, of: selected)
                }
            }
        }
        .frame(width: displaySize.width, height: displaySize.height, alignment: .topLeading)
        .sensoryFeedback(.impact(weight: .light), trigger: phase == .idle)
        .onChange(of: hasSecondFinger) { _, has in
            secondFingerChanged(isDown: has)
        }
    }

    private func secondFingerChanged(isDown: Bool) {
        guard isDown else {
            if phase == .cancelled { phase = .idle }
            return
        }
        cancelHold()
        switch phase {
        case .drawing:
            model.cancelArrowDrawing()
        case .reshaping:
            model.finishArrowGesture()
        case .pressing:
            break
        case .idle, .cancelled:
            return
        }
        phase = .cancelled
    }

    // MARK: Pieces

    private var drawingSurface: some View {
        Color.clear
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel("Drag to draw an arrow")
            .accessibilityIdentifier("editor.arrowSurface")
            .gesture(
                drag(
                    draws: true,
                    begin: { start in model.beginArrow(at: PixelPoint(clamped(pixel(start)))) },
                    shape: { arrow, moved in arrow.moving(end: shifted(arrow.start, by: moved)) },
                    tap: { model.selectArrow(nil) })
            )
    }

    private func shaft(_ arrow: Arrow) -> some View {
        Color.clear
            .contentShape(hitPath(arrow))
            .gesture(
                drag(
                    draws: false,
                    holds: true,
                    begin: { _ in model.beginArrowReshape(arrow.id) },
                    shape: { from, moved in from.moved(by: limited(moved, for: from)) },
                    tap: { model.selectArrow(arrow.id) })
            )
            .accessibilityHidden(true)
    }

    private func handle(_ part: Part, of arrow: Arrow) -> some View {
        let dot: CGFloat = (part == .control ? 11 : 14) / zoom
        let reach: CGFloat = 2 * Self.handleReach / zoom
        return Circle()
            .fill(.white)
            .overlay { Circle().strokeBorder(Theme.accent, lineWidth: 2 / zoom) }
            .frame(width: dot, height: dot)
            .shadow(color: .black.opacity(0.3), radius: 1.5)
            .frame(width: reach, height: reach)
            .contentShape(Circle())
            .position(display(point(part, of: arrow)))
            .gesture(
                drag(
                    draws: false,
                    begin: { _ in model.beginArrowReshape(arrow.id) },
                    shape: { from, moved in reshaped(from, part, by: moved) },
                    tap: {})
            )
            .accessibilityHidden(true)
    }

    // MARK: VoiceOver

    private var accessibleArrows: some View {
        let arrows = model.document.activeImage.arrows
        return ForEach(Array(arrows.enumerated()), id: \.element.id) { index, arrow in
            accessibleArrow(arrow, index: index, count: arrows.count)
        }
    }

    private func accessibleArrow(_ arrow: Arrow, index: Int, count: Int) -> some View {
        let frame: CGRect = displayBounds(of: arrow)
        let traits: AccessibilityTraits = arrow.id == model.selectedArrowID ? [.isButton, .isSelected] : .isButton
        let label: String = "Arrow \(index + 1) of \(count)"
        let value: String = "\(arrow.style.title), \(arrow.tint.title)"
        return Color.clear
            .frame(width: max(frame.width, 1), height: max(frame.height, 1))
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityHint("Swipe up or down to bend it")
            .accessibilityAddTraits(traits)
            .accessibilityAction { model.selectArrow(arrow.id) }
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: nudge(arrow, bend: 1)
                case .decrement: nudge(arrow, bend: -1)
                @unknown default: break
                }
            }
            .accessibilityDirectionActions { step in
                nudge(arrow, dx: step.width, dy: step.height)
            }
            .accessibilityAction(named: "Delete") {
                model.selectArrow(arrow.id)
                model.deleteSelectedArrow()
                AccessibilityNotification.Announcement("Arrow deleted").post()
            }
            .markOrderActions(arrow.id, model: model)
            .accessibilityIdentifier("editor.arrow.\(index)")
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
    }

    private func nudge(_ arrow: Arrow, dx: CGFloat = 0, dy: CGFloat = 0, bend: CGFloat = 0) {
        model.selectArrow(arrow.id)
        let step = max(CGFloat(max(crop.width, crop.height)) / 20, 4)
        var next = arrow.moved(by: limited(CGSize(width: dx * step, height: dy * step), for: arrow))
        if bend != 0 {
            let along = CGSize(width: arrow.end.x - arrow.start.x, height: arrow.end.y - arrow.start.y)
            let length = max(hypot(along.width, along.height), 1)
            let across = CGSize(width: -along.height / length * bend * step, height: along.width / length * bend * step)
            next.control = shifted(arrow.control, by: across)
        }
        model.setArrow(next)
    }

    // MARK: Geometry

    private func pixel(_ point: CGPoint) -> CGPoint { mapping.pixel(point) }

    private func display(_ point: PixelPoint) -> CGPoint { mapping.display(point.cgPoint) }

    private func displayCurve(of arrow: Arrow) -> ArrowGeometry.Curve {
        ArrowGeometry.Curve(start: display(arrow.start), through: display(arrow.control), end: display(arrow.end))
    }

    private func displayBounds(of arrow: Arrow) -> CGRect {
        let a = display(PixelPoint(arrow.bounds.origin))
        return CGRect(x: a.x, y: a.y, width: arrow.bounds.width * scale, height: arrow.bounds.height * scale)
    }

    private func hitPath(_ arrow: Arrow) -> Path {
        var line = Path()
        line.addLines(displayCurve(of: arrow).samples(24))
        let shortSide = Double(
            min(model.document.activeImage.orientedSize.width, model.document.activeImage.orientedSize.height))
        let head =
            CGFloat(ArrowGeometry.lineWidth(arrow.width, shortSide: shortSide)) * scale
            * 2 * ArrowGeometry.headHalfWidth
        let band = max(head, 2 * Self.shaftReach / zoom)
        return line.strokedPath(StrokeStyle(lineWidth: band, lineCap: .round, lineJoin: .round))
    }

    private func point(_ part: Part, of arrow: Arrow) -> PixelPoint {
        switch part {
        case .start: arrow.start
        case .control: arrow.control
        case .end: arrow.end
        }
    }

    private func clamped(_ point: CGPoint) -> CGPoint {
        model.onCanvas(point)
    }

    private func shifted(_ point: PixelPoint, by delta: CGSize) -> PixelPoint {
        PixelPoint(clamped(CGPoint(x: point.x + Double(delta.width), y: point.y + Double(delta.height))))
    }

    private func reshaped(_ arrow: Arrow, _ part: Part, by moved: CGSize) -> Arrow {
        switch part {
        case .start:
            return arrow.moving(start: shifted(arrow.start, by: moved))
        case .end:
            return arrow.moving(end: shifted(arrow.end, by: moved))
        case .control:
            var bent = arrow
            bent.control = shifted(arrow.control, by: moved)
            return bent
        }
    }

    /// A move that keeps both ends of the arrow on the canvas. An arrow the canvas already cuts moves freely.
    private func limited(_ moved: CGSize, for arrow: Arrow) -> CGSize {
        let bounds = model.canvasBounds
        func fit(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            low > high ? value : min(max(value, low), high)
        }
        let xs = [CGFloat(arrow.start.x), CGFloat(arrow.end.x)]
        let ys = [CGFloat(arrow.start.y), CGFloat(arrow.end.y)]
        return CGSize(
            width: fit(moved.width, bounds.minX - min(xs[0], xs[1]), bounds.maxX - max(xs[0], xs[1])),
            height: fit(moved.height, bounds.minY - min(ys[0], ys[1]), bounds.maxY - max(ys[0], ys[1])))
    }

    // MARK: Gesture

    /// `holds`: a still press with no panel open opens the hold menu (`armHold`).
    private func drag(
        draws: Bool, holds: Bool = false, begin: @escaping (CGPoint) -> Arrow?,
        shape: @escaping (Arrow, CGSize) -> Arrow, tap: @escaping () -> Void
    ) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !didHold else { return }
                let origin: Arrow
                switch phase {
                case .cancelled:
                    return
                case .drawing(let arrow), .reshaping(let arrow):
                    origin = arrow
                case .idle, .pressing:
                    guard !SelectionGeometry.isTap(value.translation, zoom: zoom), !hasSecondFinger,
                        let arrow = begin(value.startLocation)
                    else {
                        if holds, phase == .idle, model.panel == nil { armHold(at: value.startLocation) }
                        phase = .pressing
                        return
                    }
                    cancelHold()
                    origin = arrow
                    phase = draws ? .drawing(arrow) : .reshaping(arrow)
                }
                let k = scale
                let moved = CGSize(width: value.translation.width / k, height: value.translation.height / k)
                model.setArrow(shape(origin, moved))
            }
            .onEnded { _ in
                let finished = phase
                phase = .idle
                cancelHold()
                if didHold {
                    didHold = false
                    return
                }
                switch finished {
                case .drawing, .reshaping:
                    model.finishArrowGesture()
                case .idle, .pressing:
                    tap()
                case .cancelled:
                    break
                }
            }
    }

    /// After half a second of a still finger on an arrow, opens the hold menu there, as a hold on bare picture does.
    private func armHold(at start: CGPoint) {
        guard hold == nil, !hasSecondFinger else { return }
        let model = model
        let point = model.canvasPoint(ofActiveImagePoint: pixel(start))
        let reach = Double(Self.shaftReach / zoom / scale)
        hold = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            didHold = true
            model.openHoldMenu(atCanvas: point, reach: reach)
        }
    }

    private func cancelHold() {
        hold?.cancel()
        hold = nil
    }
}
