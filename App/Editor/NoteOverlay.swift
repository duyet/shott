import SwiftUI

struct NoteOverlay: View {
    let model: EditorModel
    let displaySize: CGSize
    let imageFrame: CGRect
    let zoom: CGFloat
    /// A pinch or a two-finger pan is running. A move or a turn in progress ends where it is.
    let hasSecondFinger: Bool

    @State private var phase = Phase.idle
    @State private var isUpright = false
    /// The last touch on a note or its handle lifted inside the tap slop. Its tap comes after the double-tap window,
    /// once the drag has ended, so a press that moved the note never also counts as a tap.
    @State private var lastTouchWasTap = false
    /// A still press on a note with no panel open opens the hold menu there, as it does on bare picture.
    @State private var hold: Task<Void, Never>?
    @State private var didHold = false

    private enum Phase: Equatable {
        case idle
        case pressing
        case moving(TextNote)
        case turning(TextNote, handle: CGPoint)
        case cancelled
    }

    private static let reach: CGFloat = 10
    private static let handleReach: CGFloat = 22
    private static let snapAngle = 4 * Double.pi / 180

    private var crop: PixelRect { Layout.effectiveCrop(model.document.activeImage) }
    private var mapping: ImageMapping { ImageMapping(imageFrame: imageFrame, crop: crop) }
    private var scale: CGFloat { mapping.scale }
    private var shortSide: Double {
        let size = model.document.activeImage.orientedSize
        return Double(min(size.width, size.height))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if model.isEditingText {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        model.finishEditingText()
                    }
                    .accessibilityHidden(true)
            } else if model.panel == .text {
                addingSurface
            }
            ForEach(model.document.activeImage.texts) { note in
                touchArea(note)
            }
            if let edited = editedNote { editor(edited) }
            accessibleNotes
            if let selected = model.selectedText {
                outline(selected)
                handle(selected)
            }
        }
        .frame(width: displaySize.width, height: displaySize.height, alignment: .topLeading)
        .sensoryFeedback(.impact(weight: .light), trigger: phase == .idle)
        .sensoryFeedback(.selection, trigger: isUpright) { _, upright in upright }
        .onChange(of: hasSecondFinger) { _, isDown in
            guard isDown else {
                if phase == .cancelled { phase = .idle }
                return
            }
            cancelHold()
            switch phase {
            case .moving, .turning:
                model.finishTextGesture()
                phase = .cancelled
            case .pressing:
                phase = .cancelled
            case .idle, .cancelled:
                break
            }
        }
    }

    // MARK: Pieces

    private var editedNote: TextNote? {
        guard let id = model.editingTextID else { return nil }
        return model.document.activeImage.texts.first { $0.id == id }
    }

    /// The text view the words are typed in, on the note itself: centered on it, turned with it, and as big as its
    /// box, so the box grows with each letter. It takes the touches on the note while it is typed in, for the caret
    /// and the selection.
    private func editor(_ note: TextNote) -> some View {
        NoteTextEditor(
            note: note, shortSide: shortSide, scale: scale, zoom: zoom, selectsAll: model.isEditingPlaceholder,
            onChange: { model.setTextString($0) },
            onEnd: {
                guard model.editingTextID == note.id else { return }
                model.finishEditingText()
            }
        )
        .id(note.id)
        .rotationEffect(.radians(note.rotation))
        .position(display(note.center.cgPoint))
    }

    private var addingSurface: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                EditorCanvas.singleTap { location in
                    model.addText(at: PixelPoint(clamped(pixel(location))))
                }
            )
            .accessibilityElement()
            .accessibilityLabel("Tap to add text")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.addTextInView() }
            .accessibilityIdentifier("editor.textSurface")
    }

    private func touchArea(_ note: TextNote) -> some View {
        Color.clear
            .contentShape(polygon(noteLayout(of: note).corners(margin: Self.reach / zoom / max(scale, 0.0001))))
            .gesture(
                drag(
                    holds: true,
                    begin: { model.beginTextReshape(note.id).map { Phase.moving($0) } },
                    shape: { phase, moved in
                        guard case .moving(let from) = phase else { return nil }
                        var next = from
                        next.center = PixelPoint(
                            clamped(CGPoint(x: from.center.x + moved.width, y: from.center.y + moved.height)))
                        return next
                    })
            )
            .simultaneousGesture(EditorCanvas.singleTap { _ in tapped(note) })
            .accessibilityHidden(true)
    }

    private func outline(_ note: TextNote) -> some View {
        polygon(noteLayout(of: note).corners)
            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2 / zoom, lineJoin: .round))
            .shadow(color: .black.opacity(0.35), radius: 1)
            .allowsHitTesting(false)
    }

    /// One handle on the box's bottom trailing corner: how far it is from the center sizes the note, and its angle
    /// turns it. The dot stays small. Its touch area is 44 points and sits a little outward of the corner, so a small
    /// note, such as the placeholder, keeps its center free for a tap and a drag. A tap on the handle edits the note,
    /// as a tap on the note does.
    private func handle(_ note: TextNote) -> some View {
        let corner = display(noteLayout(of: note).corners[2])
        let center = display(note.center.cgPoint)
        let away = CGVector(dx: corner.x - center.x, dy: corner.y - center.y)
        let length = max(hypot(away.dx, away.dy), 0.0001)
        let push = Self.handleReach / zoom / 2
        let touch = CGPoint(x: corner.x + away.dx / length * push, y: corner.y + away.dy / length * push)
        let dot: CGFloat = 14 / zoom
        let reach: CGFloat = 2 * Self.handleReach / zoom
        return ZStack(alignment: .topLeading) {
            Circle()
                .fill(.white)
                .overlay { Circle().strokeBorder(Theme.accent, lineWidth: 2 / zoom) }
                .frame(width: dot, height: dot)
                .shadow(color: .black.opacity(0.3), radius: 1.5)
                .position(corner)
                .allowsHitTesting(false)
            Color.clear
                .frame(width: reach, height: reach)
                .contentShape(Circle())
                .position(touch)
                .gesture(
                    drag(
                        begin: {
                            model.beginTextReshape(note.id).map {
                                Phase.turning($0, handle: noteLayout(of: $0).corners[2])
                            }
                        },
                        shape: { phase, moved in
                            guard case .turning(let from, let corner) = phase else { return nil }
                            return turned(from, handle: corner, by: moved)
                        })
                )
                .simultaneousGesture(EditorCanvas.singleTap { _ in tapped(note) })
        }
        .accessibilityHidden(true)
    }

    private func tapped(_ note: TextNote) {
        guard lastTouchWasTap else { return }
        lastTouchWasTap = false
        if model.editingTextID == note.id { return }
        if model.selectedTextID == note.id {
            model.editText(note.id)
        } else {
            model.selectText(note.id)
        }
    }

    // MARK: VoiceOver

    private var accessibleNotes: some View {
        let notes = model.document.activeImage.texts
        return ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
            accessibleNote(note, index: index, count: notes.count)
        }
    }

    private func accessibleNote(_ note: TextNote, index: Int, count: Int) -> some View {
        let bounds = noteLayout(of: note).bounds
        let a = display(bounds.origin)
        let frame = CGRect(x: a.x, y: a.y, width: bounds.width * scale, height: bounds.height * scale)
        let traits: AccessibilityTraits = note.id == model.selectedTextID ? [.isButton, .isSelected] : .isButton
        let label: String = "Text \(index + 1) of \(count): \(note.string)"
        let value: String = "\(note.style.title), \(note.tint.title)"
        return Color.clear
            // At least 44 points each way, so a small note is still a target.
            .frame(width: max(frame.width, 44), height: max(frame.height, 44))
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityHint("Swipe up or down to make it bigger or smaller")
            .accessibilityAddTraits(traits)
            .accessibilityAction { model.selectText(note.id) }
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: resize(note, by: 0.1)
                case .decrement: resize(note, by: -0.1)
                @unknown default: break
                }
            }
            .accessibilityDirectionActions { step in
                nudge(note, dx: step.width, dy: step.height)
            }
            .accessibilityAction(named: "Edit") { model.editText(note.id) }
            .markOrderActions(note.id, model: model)
            .accessibilityAction(named: "Delete") {
                model.selectText(note.id)
                model.deleteSelectedText()
                AccessibilityNotification.Announcement("Text deleted").post()
            }
            .accessibilityIdentifier("editor.note.\(index)")
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
    }

    private func nudge(_ note: TextNote, dx: CGFloat, dy: CGFloat) {
        model.selectText(note.id)
        let step = max(CGFloat(max(crop.width, crop.height)) / 20, 4)
        var next = note
        next.center = PixelPoint(clamped(CGPoint(x: note.center.x + dx * step, y: note.center.y + dy * step)))
        model.setText(next)
    }

    private func resize(_ note: TextNote, by delta: Double) {
        model.selectText(note.id)
        model.chooseTextSize(note.size + delta)
    }

    // MARK: Geometry

    private func noteLayout(of note: TextNote) -> TextNoteLayout {
        TextNoteLayout(note, shortSide: shortSide)
    }

    private func pixel(_ point: CGPoint) -> CGPoint { mapping.pixel(point) }

    private func display(_ point: CGPoint) -> CGPoint { mapping.display(point) }

    private func polygon(_ corners: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(corners.map(display))
        path.closeSubpath()
        return path
    }

    private func clamped(_ point: CGPoint) -> CGPoint {
        model.onCanvas(point)
    }

    private func turned(_ note: TextNote, handle: CGPoint, by moved: CGSize) -> TextNote {
        let center = note.center.cgPoint
        let start = CGVector(dx: handle.x - center.x, dy: handle.y - center.y)
        let now = CGVector(dx: start.dx + moved.width, dy: start.dy + moved.height)
        let startLength = max(hypot(start.dx, start.dy), 1)
        let ratio = hypot(now.dx, now.dy) / startLength
        var next = note
        let fontSize = TextNoteLayout.fontSize(note.size, shortSide: shortSide) * Double(ratio)
        next.size = model.clampedTextSize(
            TextNoteLayout.size(forFontSize: fontSize, shortSide: shortSide), for: note)
        let angle = note.rotation + Double(atan2(now.dy, now.dx) - atan2(start.dy, start.dx))
        let rotation = remainder(angle, 2 * Double.pi)
        let upright = abs(rotation) < Self.snapAngle
        if upright != isUpright { isUpright = upright }
        next.rotation = upright ? 0 : rotation
        return next
    }

    // MARK: Gesture

    /// `holds`: a still press with no panel open opens the hold menu (`armHold`).
    private func drag(
        holds: Bool = false, begin: @escaping () -> Phase?, shape: @escaping (Phase, CGSize) -> TextNote?
    ) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !didHold else { return }
                switch phase {
                case .cancelled:
                    return
                case .moving, .turning:
                    break
                case .idle, .pressing:
                    guard !SelectionGeometry.isTap(value.translation, zoom: zoom), !hasSecondFinger,
                        let started = begin()
                    else {
                        if holds, phase == .idle, model.panel == nil, !model.isEditingText {
                            armHold(at: value.startLocation)
                        }
                        phase = .pressing
                        return
                    }
                    cancelHold()
                    phase = started
                }
                let k = scale
                let moved = CGSize(width: value.translation.width / k, height: value.translation.height / k)
                if let next = shape(phase, moved) { model.setText(next) }
            }
            .onEnded { _ in
                let finished = phase
                phase = .idle
                isUpright = false
                cancelHold()
                if didHold {
                    didHold = false
                    lastTouchWasTap = false
                    return
                }
                lastTouchWasTap = finished == .idle || finished == .pressing
                switch finished {
                case .moving, .turning:
                    model.finishTextGesture()
                case .idle, .pressing, .cancelled:
                    break
                }
            }
    }

    /// After half a second of a still finger on a note, opens the hold menu there, as a hold on bare picture does.
    private func armHold(at start: CGPoint) {
        guard hold == nil, !hasSecondFinger else { return }
        let model = model
        let point = model.canvasPoint(ofActiveImagePoint: pixel(start))
        let reach = Double(Self.reach / zoom / max(scale, 0.0001))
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
