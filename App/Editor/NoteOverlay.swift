import SwiftUI

/// Text notes on the image and the backdrop around it, with no panel open and in the Text tool. With the tool open a
/// tap anywhere on the canvas off a note adds a note there. A tap on a note picks it, a tap on the picked note types
/// in it, right there on the canvas (`NoteTextEditor`), and a drag moves it. The picked note shows its box and one
/// corner handle that sizes and turns it at once, also while it is typed in. The render, or the note's own layer
/// while it is typed in or moved, already shows the words, so this view draws only the box, the handle and the caret.
struct NoteOverlay: View {
    let model: EditorModel
    let displaySize: CGSize
    /// Where the cropped screenshot sits in the render. It is inset when a backdrop shows around it.
    let imageFrame: CGRect
    /// The canvas zoom. This view is scaled by it, so touch distances divide by it to stay the same on screen.
    let zoom: CGFloat
    /// A pinch or a two-finger pan is running. A move or a turn in progress ends where it is.
    let hasSecondFinger: Bool

    @Environment(\.layoutStyle) private var layoutStyle
    @State private var phase = Phase.idle
    /// The turn sits on upright, which the handle snaps to.
    @State private var isUpright = false
    /// The last touch on a note or its handle lifted inside the tap slop. Its tap comes after the double-tap window,
    /// once the drag has ended, so a press that moved the note never also counts as a tap.
    @State private var lastTouchWasTap = false

    private enum Phase: Equatable {
        case idle
        /// A finger is down and has not moved past the tap slop.
        case pressing
        /// The note as it was when the drag began.
        case moving(TextNote)
        /// The note as it was when the drag began, and where its handle was, in image pixels.
        case turning(TextNote, handle: CGPoint)
        case cancelled
    }

    /// A note grabs this many points outside its box, so a small one is still easy to touch.
    private static let reach: CGFloat = 10
    private static let handleReach: CGFloat = 22
    /// A turn this close to upright snaps to it.
    private static let snapAngle = 4 * Double.pi / 180

    private var crop: PixelRect { Layout.effectiveCrop(model.document.activeImage) }
    /// Display points per image pixel.
    private var scale: CGFloat { imageFrame.width / CGFloat(max(crop.width, 1)) }
    private var shortSide: Double {
        let size = model.document.activeImage.orientedSize
        return Double(min(size.width, size.height))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if model.isEditingText {
                // A tap away from the note ends the typing, as Done does.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        model.finishEditingText()
                        // As Done does: the note shows with its bar, where it is styled.
                        if !layoutStyle.panelsBeside { model.panel = nil }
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

    /// The note whose words are being typed.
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

    /// The part of the image that takes touches for a note: its turned box, a little larger.
    private func touchArea(_ note: TextNote) -> some View {
        Color.clear
            .contentShape(polygon(noteLayout(of: note).corners(margin: Self.reach / zoom / max(scale, 0.0001))))
            .gesture(
                drag(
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
            model.editText(note.id, inPanel: layoutStyle.panelsBeside)
        } else {
            model.selectText(note.id)
        }
    }

    // MARK: VoiceOver

    /// One element per note, so VoiceOver can pick, type in, move, size and delete it without a drag.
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
            .accessibilityAction(named: "Edit") { model.editText(note.id, inPanel: layoutStyle.panelsBeside) }
            .accessibilityAction(named: "Delete") {
                model.selectText(note.id)
                model.deleteSelectedText()
                AccessibilityNotification.Announcement("Text deleted").post()
            }
            .accessibilityIdentifier("editor.note.\(index)")
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
    }

    /// Moves a note one step (1/20 of the picture's long side). One call is one undo step.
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

    private func pixel(_ point: CGPoint) -> CGPoint {
        let local = CGPoint(x: point.x - imageFrame.minX, y: point.y - imageFrame.minY)
        return SelectionGeometry.pixelPoint(local, displaySize: imageFrame.size, crop: crop)
    }

    private func display(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: imageFrame.minX + (point.x - CGFloat(crop.x)) * scale,
            y: imageFrame.minY + (point.y - CGFloat(crop.y)) * scale)
    }

    private func polygon(_ corners: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(corners.map(display))
        path.closeSubpath()
        return path
    }

    /// Keeps a center on the canvas, so the note stays in reach. It may sit on the backdrop.
    private func clamped(_ point: CGPoint) -> CGPoint {
        model.onCanvas(point)
    }

    /// The note with its handle moved by `moved` image pixels: the handle's distance from the center sets the size,
    /// and its angle the turn. Near upright it snaps upright.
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

    /// The one drag the notes and the handle use. A press that stays inside the tap slop is a tap, which `tapped`
    /// takes once the double-tap window has passed. Past it, `begin` starts the change and gives the phase it runs in,
    /// and `shape` gives the note for how far the finger has moved since, in image pixels. The whole drag is one undo
    /// step.
    private func drag(begin: @escaping () -> Phase?, shape: @escaping (Phase, CGSize) -> TextNote?) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                switch phase {
                case .cancelled:
                    return
                case .moving, .turning:
                    break
                case .idle, .pressing:
                    guard !SelectionGeometry.isTap(value.translation, zoom: zoom), !hasSecondFinger,
                        let started = begin()
                    else {
                        phase = .pressing
                        return
                    }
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
                lastTouchWasTap = finished == .idle || finished == .pressing
                switch finished {
                case .moving, .turning:
                    model.finishTextGesture()
                case .idle, .pressing, .cancelled:
                    break
                }
            }
    }
}
