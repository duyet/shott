import SwiftUI

/// Where a finger touches a line, an arrow or a note on screen: the line widened to `EditorModel.lineReach` points each
/// side, an arrow as wide as its head or the line reach, and a note's turned box with a `noteReach` margin.
/// `MarkTouchOverlay` and the tools' overlays take touches with these, using `MarkHit`'s width rules so they agree.
struct MarkTouchShape {
    let mapping: ImageMapping
    let zoom: CGFloat
    let shortSide: Double

    /// How many image pixels one point on screen spans at this mapping and zoom.
    var pixelsPerPoint: Double { Double(1 / zoom / max(mapping.scale, 0.0001)) }

    func path(_ mark: Mark) -> Path {
        let scale = mapping.scale
        switch mark {
        case .stroke(let stroke):
            let line = Path(StrokeGeometry.path(stroke.points.map { mapping.display($0.cgPoint) }))
            let reach = Double(EditorModel.lineReach) * pixelsPerPoint
            let width = CGFloat(MarkHit.strokeTouchWidth(stroke, shortSide: shortSide, reach: reach)) * scale
            return line.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        case .arrow(let arrow):
            var line = Path()
            let curve = ArrowGeometry.Curve(
                start: mapping.display(arrow.start.cgPoint), through: mapping.display(arrow.control.cgPoint),
                end: mapping.display(arrow.end.cgPoint))
            line.addLines(curve.samples())
            let reach = Double(EditorModel.lineReach) * pixelsPerPoint
            let width = CGFloat(MarkHit.arrowTouchWidth(arrow, shortSide: shortSide, reach: reach)) * scale
            return line.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        case .note(let note):
            let margin = EditorModel.noteReach / zoom / max(scale, 0.0001)
            var box = Path()
            box.addLines(TextNoteLayout(note, shortSide: shortSide).corners(margin: margin).map(mapping.display))
            box.closeSubpath()
            return box
        }
    }
}

/// With no tool open, the touches on the lines, arrows and notes of the active screenshot. A touch goes to the mark
/// drawn on top where it lands (`EditorModel.markTouched`), whatever its kind: a tap picks it, a drag moves it and a
/// still press opens the hold menu on it. The picked mark's handles and the note being typed in lie over this layer,
/// so they keep their touches.
struct MarkTouchOverlay: View {
    let model: EditorModel
    let displaySize: CGSize
    let imageFrame: CGRect
    let zoom: CGFloat
    /// A pinch or a two-finger pan is running. A move in progress ends where it is.
    let hasSecondFinger: Bool

    @State private var phase = Phase.idle
    @State private var hold: Task<Void, Never>?
    @State private var didHold = false
    /// A note the last touch tapped. Its tap comes after the double-tap window, once the drag has ended, so a press
    /// that moved the note never also counts as a tap, and a double tap zooms without typing in it.
    @State private var tappedNote: UUID?

    private enum Phase: Equatable {
        case idle
        case pressing
        case moving(Mark)
        case cancelled
    }

    private var crop: PixelRect { Layout.effectiveCrop(model.document.activeImage) }
    private var mapping: ImageMapping { ImageMapping(imageFrame: imageFrame, crop: crop) }
    private var scale: CGFloat { mapping.scale }
    private var shape: MarkTouchShape {
        let size = model.document.activeImage.orientedSize
        return MarkTouchShape(mapping: mapping, zoom: zoom, shortSide: Double(min(size.width, size.height)))
    }

    var body: some View {
        let shape = self.shape
        ZStack(alignment: .topLeading) {
            // Bottom to top, so where touch areas overlap the one drawn on top takes the touch.
            ForEach(model.document.activeImage.marks, id: \.id) { mark in
                Color.clear
                    .contentShape(shape.path(mark))
                    .gesture(drag(touched: mark.id))
                    .simultaneousGesture(EditorCanvas.singleTap { _ in noteTapped() })
                    .accessibilityHidden(true)
            }
        }
        .frame(width: displaySize.width, height: displaySize.height, alignment: .topLeading)
        .sensoryFeedback(.impact(weight: .light), trigger: phase == .idle)
        .onChange(of: hasSecondFinger) { _, isDown in
            guard isDown else {
                if phase == .cancelled { phase = .idle }
                return
            }
            cancelHold()
            switch phase {
            case .moving(let mark):
                model.finishMarkMove(mark)
                phase = .cancelled
            case .pressing:
                phase = .cancelled
            case .idle, .cancelled:
                break
            }
        }
    }

    private func picked(at location: CGPoint, touched: UUID) -> Mark? {
        model.markTouched(
            at: PixelPoint(mapping.pixel(location)), pixelsPerPoint: Double(1 / zoom / max(scale, 0.0001)),
            touched: touched)
    }

    private func noteTapped() {
        guard let id = tappedNote else { return }
        tappedNote = nil
        model.tapMark(id)
    }

    private func drag(touched: UUID) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !didHold else { return }
                let origin: Mark
                switch phase {
                case .cancelled:
                    return
                case .moving(let mark):
                    origin = mark
                case .idle, .pressing:
                    guard !SelectionGeometry.isTap(value.translation, zoom: zoom), !hasSecondFinger,
                        let mark = picked(at: value.startLocation, touched: touched),
                        let started = model.beginMarkMove(mark.id)
                    else {
                        if phase == .idle { armHold(at: value.startLocation) }
                        phase = .pressing
                        return
                    }
                    cancelHold()
                    origin = started
                    phase = .moving(started)
                }
                let k = scale
                let moved = CGSize(width: value.translation.width / k, height: value.translation.height / k)
                model.moveMark(origin, by: moved)
            }
            .onEnded { value in
                let finished = phase
                phase = .idle
                tappedNote = nil
                cancelHold()
                if didHold {
                    didHold = false
                    return
                }
                switch finished {
                case .moving(let mark):
                    model.finishMarkMove(mark)
                case .idle, .pressing:
                    guard let mark = picked(at: value.startLocation, touched: touched) else { break }
                    if case .note = mark {
                        tappedNote = mark.id
                    } else {
                        model.tapMark(mark.id)
                    }
                case .cancelled:
                    break
                }
            }
    }

    /// After half a second of a still finger on a mark, opens the hold menu there, as a hold on bare picture does.
    private func armHold(at start: CGPoint) {
        guard hold == nil, !hasSecondFinger else { return }
        let model = model
        let point = model.canvasPoint(ofActiveImagePoint: mapping.pixel(start))
        let pixelsPerPoint = shape.pixelsPerPoint
        hold = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            didHold = true
            let scale =
                Layout.composition(for: model.document).placement(of: model.document.activeImageID)?.scale ?? 1
            // Canvas pixels per screen point. `pixelsPerPoint` is already image pixels, and the model divides by
            // the scale again, including after the active screenshot changes.
            model.openHoldMenu(atCanvas: point, pixelsPerPoint: pixelsPerPoint * scale)
        }
    }

    private func cancelHold() {
        hold?.cancel()
        hold = nil
    }
}
