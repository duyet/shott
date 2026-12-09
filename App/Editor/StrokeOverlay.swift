import SwiftUI

/// Free lines on the image and the backdrop around it. In the Draw tool with Pen or Marker a one-finger drag anywhere
/// on the canvas draws a line, shown live under the finger and added as one undo step when it lifts; with Eraser a drag
/// takes away every line and arrow it touches. A tap picks a line, and a tap on an arrow opens the Arrow tool on it.
/// With no panel open a tap on a line picks it and a drag on it moves it, and in Draw the picked line moves the same
/// way. The render already shows the lines, so this view draws only the one in progress and the frame around the
/// picked one.
struct StrokeOverlay: View {
    let model: EditorModel
    let displaySize: CGSize
    /// Where the cropped screenshot sits in the render. It is inset when a backdrop shows around it.
    let imageFrame: CGRect
    /// The canvas zoom. This view is scaled by it, so touch distances divide by it to stay the same on screen.
    let zoom: CGFloat
    /// A pinch or a two-finger pan is running. A line being drawn is dropped, so neither leaves one behind.
    let hasSecondFinger: Bool

    @State private var phase = Phase.idle
    /// The line being drawn, in this view's points.
    @State private var live: [CGPoint] = []
    /// A still press on a line with no panel open copies the words under it, as it does on bare image, so a
    /// highlight never hides the words it marks from a hold.
    @State private var hold: Task<Void, Never>?
    @State private var didHold = false
    /// The last touch on the drawing surface lifted inside the tap slop. Its tap comes after the double-tap window,
    /// once the drag has ended, so a line drawn never also counts as a tap.
    @State private var lastTouchWasTap = false

    private enum Phase: Equatable {
        case idle
        /// A finger is down and has not moved past the tap slop.
        case pressing
        case drawing
        /// Where the eraser last was, in this view's points.
        case erasing(CGPoint)
        /// The line as it was when the move began.
        case moving(Stroke)
        case cancelled
    }

    /// A line grabs within this many points of its edge, and the eraser reaches this far.
    private static let reach: CGFloat = 14

    private var crop: PixelRect { Layout.effectiveCrop(model.document.activeImage) }
    /// Display points per image pixel.
    private var scale: CGFloat { imageFrame.width / CGFloat(max(crop.width, 1)) }
    private var shortSide: Double {
        let size = model.document.activeImage.orientedSize
        return Double(min(size.width, size.height))
    }
    /// The touch reach in image pixels.
    private var reachPixels: Double { Double(Self.reach / zoom / scale) }
    private var drawsHere: Bool { model.panel == .draw }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if drawsHere { drawingSurface }
            ForEach(movableStrokes) { stroke in
                band(stroke)
            }
            livePath
            if let selected = model.selectedStroke { outline(selected) }
            accessibleStrokes
        }
        .frame(width: displaySize.width, height: displaySize.height, alignment: .topLeading)
        .onChange(of: hasSecondFinger) { _, has in
            secondFingerChanged(isDown: has)
        }
    }

    /// With no panel open every line takes a drag to move it. In Draw only the picked one does, so a drag across
    /// other lines draws over them.
    private var movableStrokes: [Stroke] {
        if model.panel == nil { return model.document.activeImage.strokes }
        guard model.panel == .draw, model.drawMode != .eraser, let selected = model.selectedStroke else { return [] }
        return [selected]
    }

    private func secondFingerChanged(isDown: Bool) {
        guard isDown else {
            if phase == .cancelled { phase = .idle }
            return
        }
        cancelHold()
        switch phase {
        case .drawing:
            live = []
        case .erasing, .moving:
            model.endGesture()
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
            .accessibilityLabel(model.drawMode == .eraser ? "Drag to erase" : "Drag to draw on the picture")
            .accessibilityIdentifier("editor.drawSurface")
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged(surfaceChanged)
                    .onEnded(surfaceEnded)
            )
            .simultaneousGesture(EditorCanvas.singleTap(surfaceTapped))
    }

    private func surfaceChanged(_ value: DragGesture.Value) {
        switch phase {
        case .cancelled, .moving:
            return
        case .idle, .pressing:
            guard !SelectionGeometry.isTap(value.translation, zoom: zoom), !hasSecondFinger else {
                phase = .pressing
                return
            }
            if model.drawMode == .eraser {
                model.beginErasing()
                erase(from: value.startLocation, to: value.location)
                phase = .erasing(value.location)
            } else {
                live = [value.startLocation, value.location]
                phase = .drawing
            }
        case .drawing:
            guard let last = live.last,
                hypot(value.location.x - last.x, value.location.y - last.y) >= 0.5 / zoom
            else { return }
            live.append(value.location)
        case .erasing(let last):
            erase(from: last, to: value.location)
            phase = .erasing(value.location)
        }
    }

    private func surfaceEnded(_ value: DragGesture.Value) {
        let finished = phase
        phase = .idle
        lastTouchWasTap = finished == .idle || finished == .pressing
        switch finished {
        case .drawing:
            model.addStroke(live.map { PixelPoint(pixel($0)) })
            live = []
        case .erasing:
            model.endGesture()
        case .idle, .pressing, .moving, .cancelled:
            break
        }
    }

    /// A tap that was no double tap: it picks a line or an arrow, lets go of the pick, or leaves a dot.
    private func surfaceTapped(at location: CGPoint) {
        guard lastTouchWasTap else { return }
        lastTouchWasTap = false
        model.tapInDraw(at: PixelPoint(pixel(location)), reach: reachPixels)
    }

    /// Erases along the finger's path, a step at a time, so a quick swipe still meets a thin line.
    private func erase(from start: CGPoint, to end: CGPoint) {
        let step = max(Self.reach / zoom / 2, 1)
        let steps = max(Int((hypot(end.x - start.x, end.y - start.y) / step).rounded(.up)), 1)
        for index in 0...steps {
            let t = CGFloat(index) / CGFloat(steps)
            let point = CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t)
            model.erase(at: PixelPoint(pixel(point)), reach: reachPixels)
        }
    }

    /// The line under the finger, drawn with the same geometry the render uses. Like the render, it is not cut at the
    /// picture's edge: a line can run onto the backdrop.
    private var livePath: some View {
        let (kind, tint, width) = model.activeStroke
        let lineWidth = CGFloat(StrokeGeometry.lineWidth(kind, width: width, shortSide: shortSide)) * scale
        let path = Path(StrokeGeometry.path(live))
        return
            path
            .stroke(
                tint.color,
                style: StrokeStyle(lineWidth: lineWidth, lineCap: kind == .pen ? .round : .square, lineJoin: .round)
            )
            .opacity(kind == .marker ? Double(StrokeRenderer.markerAlpha) : 1)
            .blendMode(kind == .marker ? .multiply : .normal)
            .frame(width: displaySize.width, height: displaySize.height, alignment: .topLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The part of the image that takes touches for a line: a band along it, at least a finger wide.
    private func band(_ stroke: Stroke) -> some View {
        Color.clear
            .contentShape(hitPath(stroke))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard !didHold else { return }
                        let origin: Stroke
                        switch phase {
                        case .cancelled, .drawing, .erasing:
                            return
                        case .moving(let stroke):
                            origin = stroke
                        case .idle, .pressing:
                            guard !SelectionGeometry.isTap(value.translation, zoom: zoom), !hasSecondFinger else {
                                if phase == .idle, model.panel == nil { armHold(at: value.startLocation) }
                                phase = .pressing
                                return
                            }
                            cancelHold()
                            guard let stroke = model.beginStrokeMove(stroke.id) else {
                                phase = .pressing
                                return
                            }
                            origin = stroke
                            phase = .moving(stroke)
                        }
                        let moved = CGSize(
                            width: value.translation.width / scale, height: value.translation.height / scale)
                        model.setStroke(origin.moved(by: moved))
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
                        case .moving:
                            model.endGesture()
                        case .idle, .pressing:
                            model.selectStroke(stroke.id)
                        case .drawing, .erasing, .cancelled:
                            break
                        }
                    }
            )
            .accessibilityHidden(true)
    }

    /// After half a second of a still finger, copies the words under it, as a hold on bare image does.
    private func armHold(at start: CGPoint) {
        guard hold == nil, !hasSecondFinger else { return }
        let model = model
        let point = model.canvasPoint(ofActiveImagePoint: pixel(start))
        hold = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            didHold = true
            await model.copyText(atCanvas: point)
        }
    }

    private func cancelHold() {
        hold?.cancel()
        hold = nil
    }

    /// A dashed frame around the picked line, so it reads as picked.
    private func outline(_ stroke: Stroke) -> some View {
        let frame = displayBounds(of: stroke).insetBy(dx: -4 / zoom, dy: -4 / zoom)
        return RoundedRectangle(cornerRadius: 6 / zoom, style: .continuous)
            .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5 / zoom, dash: [5 / zoom, 4 / zoom]))
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: VoiceOver

    /// One element per line, so VoiceOver can pick, move and delete it without a drag.
    private var accessibleStrokes: some View {
        let strokes = model.document.activeImage.strokes
        return ForEach(Array(strokes.enumerated()), id: \.element.id) { index, stroke in
            accessibleStroke(stroke, index: index, count: strokes.count)
        }
    }

    private func accessibleStroke(_ stroke: Stroke, index: Int, count: Int) -> some View {
        let frame = displayBounds(of: stroke)
        let traits: AccessibilityTraits = stroke.id == model.selectedStrokeID ? [.isButton, .isSelected] : .isButton
        let kind = stroke.kind == .pen ? "Pen line" : "Marker line"
        return Color.clear
            .frame(width: max(frame.width, 1), height: max(frame.height, 1))
            .accessibilityElement()
            .accessibilityLabel("\(kind) \(index + 1) of \(count)")
            .accessibilityValue(stroke.tint.title)
            .accessibilityAddTraits(traits)
            .accessibilityAction { model.selectStroke(stroke.id) }
            .accessibilityDirectionActions { step in
                model.selectStroke(stroke.id)
                let distance = max(CGFloat(max(crop.width, crop.height)) / 20, 4)
                model.setStroke(stroke.moved(by: CGSize(width: step.width * distance, height: step.height * distance)))
            }
            .accessibilityAction(named: "Delete") {
                model.selectStroke(stroke.id)
                model.deleteSelectedStroke()
                AccessibilityNotification.Announcement("Line deleted").post()
            }
            .accessibilityIdentifier("editor.stroke.\(index)")
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
    }

    // MARK: Geometry

    private func pixel(_ point: CGPoint) -> CGPoint {
        let local = CGPoint(x: point.x - imageFrame.minX, y: point.y - imageFrame.minY)
        return SelectionGeometry.pixelPoint(local, displaySize: imageFrame.size, crop: crop)
    }

    private func display(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: imageFrame.minX + (point.x - CGFloat(crop.x)) * scale,
            y: imageFrame.minY + (point.y - CGFloat(crop.y)) * scale)
    }

    private func displayBounds(of stroke: Stroke) -> CGRect {
        let bounds = StrokeGeometry.bounds(of: stroke, shortSide: shortSide)
        guard !bounds.isNull else { return .zero }
        let origin = display(bounds.origin)
        return CGRect(x: origin.x, y: origin.y, width: bounds.width * scale, height: bounds.height * scale)
    }

    private func hitPath(_ stroke: Stroke) -> Path {
        let line = Path(StrokeGeometry.path(stroke.points.map { display($0.cgPoint) }))
        let width = CGFloat(StrokeGeometry.lineWidth(stroke.kind, width: stroke.width, shortSide: shortSide)) * scale
        let band = max(width, 2 * Self.reach / zoom)
        return line.strokedPath(StrokeStyle(lineWidth: band, lineCap: .round, lineJoin: .round))
    }
}
