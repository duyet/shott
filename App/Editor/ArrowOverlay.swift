import SwiftUI

struct ArrowOverlay: View {
    let model: EditorModel
    let displaySize: CGSize
    let imageFrame: CGRect
    let zoom: CGFloat
    /// A pinch or a two-finger pan is running. An arrow being drawn is dropped, so neither leaves one behind.
    let hasSecondFinger: Bool

    @State private var phase = Phase.idle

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

    private var crop: PixelRect { Layout.effectiveCrop(model.document.activeImage) }
    private var mapping: ImageMapping { ImageMapping(imageFrame: imageFrame, crop: crop) }
    private var scale: CGFloat { mapping.scale }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // With no tool open `MarkTouchOverlay` takes the touches on every mark.
            if model.panel == .arrow {
                drawingSurface
                ForEach(arrowsBottomToTop) { arrow in
                    shaft(arrow)
                }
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

    /// In `ShotImage.marks` order, so where two overlap the one drawn on top takes the touch.
    private var arrowsBottomToTop: [Arrow] {
        model.document.activeImage.marks.compactMap { mark in
            guard case .arrow(let arrow) = mark else { return nil }
            return arrow
        }
    }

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
            .contentShape(touchShape.path(.arrow(arrow)))
            .gesture(
                drag(
                    draws: false,
                    begin: { _ in model.beginArrowReshape(arrow.id) },
                    shape: { from, moved in model.movedOnCanvas(from, by: moved) },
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
        var next = model.movedOnCanvas(arrow, by: CGSize(width: dx * step, height: dy * step))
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

    private func displayBounds(of arrow: Arrow) -> CGRect {
        let a = display(PixelPoint(arrow.bounds.origin))
        return CGRect(x: a.x, y: a.y, width: arrow.bounds.width * scale, height: arrow.bounds.height * scale)
    }

    private var touchShape: MarkTouchShape {
        let size = model.document.activeImage.orientedSize
        return MarkTouchShape(mapping: mapping, zoom: zoom, shortSide: Double(min(size.width, size.height)))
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

    // MARK: Gesture

    private func drag(
        draws: Bool, begin: @escaping (CGPoint) -> Arrow?, shape: @escaping (Arrow, CGSize) -> Arrow,
        tap: @escaping () -> Void
    ) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if model.holdMenu != nil {
                    // The hold already opened. The rest of this finger must not draw.
                    phase = .cancelled
                    return
                }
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
                        phase = .pressing
                        return
                    }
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
                switch finished {
                case .drawing, .reshaping:
                    model.finishArrowGesture()
                case .idle, .pressing:
                    if model.holdMenu == nil { tap() }
                case .cancelled:
                    break
                }
            }
    }
}
