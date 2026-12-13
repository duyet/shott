import SwiftUI

/// Where the handles of the active screenshot of several sit on the fitted picture, in points: a size dot on each
/// corner of its card, a turn knob on a stem off the middle of its top edge, and a move grip on the middle of its
/// bottom edge. Each goes through the card's `Placement.transform`, so it turns with the card. When the knob would
/// leave the part of the canvas that shows, its stem points into the card instead (`knobInside`).
struct ImageHandleGeometry {
    enum Handle: Hashable, CaseIterable {
        case topLeading, topTrailing, bottomTrailing, bottomLeading, rotate, move

        static let corners: [Handle] = [.topLeading, .topTrailing, .bottomTrailing, .bottomLeading]
    }

    let placement: Placement
    /// Points per canvas pixel.
    let k: CGFloat
    let zoom: CGFloat
    var knobInside = false

    /// How far the turn knob sits off the top edge, and how far from a handle's center a touch still takes it, in
    /// points on screen.
    static let stem: CGFloat = 30
    static let reach: CGFloat = 22

    var center: CGPoint { display(CGPoint(x: placement.cardRect.midX, y: placement.cardRect.midY)) }

    /// The middle of the card's top edge, where the turn knob's stem starts.
    var stemBase: CGPoint { display(CGPoint(x: placement.cardRect.midX, y: placement.cardRect.minY)) }

    func point(of handle: Handle) -> CGPoint {
        let card = placement.cardRect
        switch handle {
        case .topLeading: return display(CGPoint(x: card.minX, y: card.minY))
        case .topTrailing: return display(CGPoint(x: card.maxX, y: card.minY))
        case .bottomTrailing: return display(CGPoint(x: card.maxX, y: card.maxY))
        case .bottomLeading: return display(CGPoint(x: card.minX, y: card.maxY))
        case .rotate:
            let stem = Self.stem / zoom / max(k, 0.0001)
            return display(CGPoint(x: card.midX, y: knobInside ? card.minY + stem : card.minY - stem))
        case .move: return display(CGPoint(x: card.midX, y: card.maxY))
        }
    }

    /// The handle a touch at `touch` takes: the nearest of `handles` within reach, or none.
    func handle(at touch: CGPoint, among handles: [Handle]) -> Handle? {
        var nearest: (handle: Handle, distance: CGFloat)?
        for handle in handles {
            let spot = point(of: handle)
            let distance = hypot(spot.x - touch.x, spot.y - touch.y)
            if distance <= Self.reach / zoom, distance < nearest?.distance ?? .infinity {
                nearest = (handle, distance)
            }
        }
        return nearest?.handle
    }

    private func display(_ canvasPoint: CGPoint) -> CGPoint {
        let turned = canvasPoint.applying(placement.transform)
        return CGPoint(x: turned.x * k, y: turned.y * k)
    }
}

/// The handles of the active screenshot when an edit holds several (issue #52): a drag on a corner dot resizes it
/// about its center, a drag on the knob turns it, snapping onto a quarter turn with a light tap, and a drag on the
/// grip moves it. With Backdrop open a drag on the card itself moves it (`BackdropMoveOverlay`), so the grip is left
/// out. Each drag is one undo step. Only the handles take touches; the rest of the picture keeps its own.
struct ImageHandlesOverlay: View {
    let model: EditorModel
    let placement: Placement
    /// Points per canvas pixel.
    let k: CGFloat
    let fitted: CGSize
    let zoom: CGFloat
    let knobInside: Bool

    private enum Adjusting: Equatable {
        case resize(from: Double, start: CGPoint, center: CGPoint)
        case rotate(from: Double, start: CGPoint, center: CGPoint)
        case move(from: ImageOffset)
    }

    /// What the turn knob's drag shows: no drag, a free angle, or a quarter turn it snapped onto.
    private enum Turn: Equatable {
        case idle, free
        case quarter(Int)
    }

    @State private var adjusting: Adjusting?

    private static let space = "imageHandles"

    static func handles(for model: EditorModel) -> [ImageHandleGeometry.Handle] {
        let all = ImageHandleGeometry.Handle.allCases
        return model.panel == nil ? all : all.filter { $0 != .move }
    }

    private var image: ShotImage? { model.document.images.first { $0.id == placement.imageID } }
    private var scale: Double { Layout.heldScale(image?.scale ?? 1, of: placement.imageID, in: model.document) }
    private var rotation: Double { image?.rotation ?? 0 }

    private var turn: Turn {
        guard case .rotate? = adjusting else { return .idle }
        let quarters = rotation / (.pi / 2)
        return quarters == quarters.rounded() ? .quarter(Int(quarters)) : .free
    }

    var body: some View {
        let geometry = ImageHandleGeometry(placement: placement, k: k, zoom: zoom, knobInside: knobInside)
        let handles = Self.handles(for: model)
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: geometry.stemBase)
                path.addLine(to: geometry.point(of: .rotate))
            }
            .stroke(Theme.accent, lineWidth: 2 / zoom)
            .allowsHitTesting(false)
            ForEach(ImageHandleGeometry.Handle.corners, id: \.self) { corner in
                sizeDot(corner, geometry: geometry)
            }
            turnKnob(geometry: geometry)
            if handles.contains(.move) { moveGrip(geometry: geometry) }
        }
        .frame(width: fitted.width, height: fitted.height, alignment: .topLeading)
        .coordinateSpace(.named(Self.space))
        .sensoryFeedback(.impact(weight: .light), trigger: turn) { old, new in
            guard case .quarter = new else { return false }
            return old != .idle
        }
    }

    // MARK: Handles

    private func sizeDot(_ corner: ImageHandleGeometry.Handle, geometry: ImageHandleGeometry) -> some View {
        Circle()
            .fill(.white)
            .overlay { Circle().strokeBorder(Theme.accent, lineWidth: 2) }
            .frame(width: 16, height: 16)
            .shadow(color: .black.opacity(0.25), radius: 1.5)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .scaleEffect(1 / zoom)
            .accessibilityElement()
            .accessibilityLabel("Size")
            .accessibilityValue("\(Int((scale * 100).rounded())) percent")
            .accessibilityHint("Drag to resize the screenshot, or swipe up or down")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step { model.setImageScale(scale * 1.1, of: placement.imageID) }
                case .decrement: step { model.setImageScale(scale / 1.1, of: placement.imageID) }
                @unknown default: break
                }
            }
            .accessibilityIdentifier("image.resize.\(corner)")
            .position(geometry.point(of: corner))
            .gesture(resize(center: geometry.center))
    }

    private func turnKnob(geometry: ImageHandleGeometry) -> some View {
        Image(systemName: "rotate.right")
            .font(Theme.Symbol.action)
            .foregroundStyle(Theme.accent)
            .frame(width: 32, height: 32)
            .background { Circle().fill(Theme.surface) }
            .overlay { Circle().strokeBorder(Theme.accent, lineWidth: 2) }
            .shadow(color: .black.opacity(0.25), radius: 1.5)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .scaleEffect(1 / zoom)
            .accessibilityElement()
            .accessibilityLabel("Turn")
            .accessibilityValue("\(Int((rotation * 180 / .pi).rounded())) degrees")
            .accessibilityHint("Drag around the screenshot to turn it, or swipe up or down")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step { model.setImageRotation(rotation + .pi / 12, of: placement.imageID) }
                case .decrement: step { model.setImageRotation(rotation - .pi / 12, of: placement.imageID) }
                @unknown default: break
                }
            }
            .accessibilityIdentifier("image.rotate")
            .position(geometry.point(of: .rotate))
            .gesture(rotate(center: geometry.center))
    }

    private func moveGrip(geometry: ImageHandleGeometry) -> some View {
        Capsule()
            .fill(Theme.accent)
            .overlay { Capsule().strokeBorder(.white, lineWidth: 1.5) }
            .frame(width: 36, height: 9)
            .shadow(color: .black.opacity(0.25), radius: 1.5)
            .frame(width: 56, height: 44)
            .contentShape(Rectangle())
            .scaleEffect(1 / zoom)
            .accessibilityElement()
            .accessibilityLabel("Move")
            .accessibilityValue(image?.offset == .zero ? "In its place" : "Moved")
            .accessibilityHint("Drag to move the screenshot, or use the actions")
            .accessibilityDirectionActions { direction in
                guard let offset = image?.offset else { return }
                step {
                    model.setImageOffset(
                        ImageOffset(x: offset.x + direction.width / 20, y: offset.y + direction.height / 20),
                        of: placement.imageID)
                }
            }
            .accessibilityIdentifier("image.move")
            .position(geometry.point(of: .move))
            .gesture(move)
    }

    // MARK: Gestures

    private func resize(center: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let start = adjusting ?? begin(.resize(from: scale, start: value.startLocation, center: center))
                guard case .resize(let from, let origin, let middle) = start else { return }
                let ratio = distance(value.location, middle) / max(distance(origin, middle), 1)
                model.setImageScale(from * Double(ratio), of: placement.imageID)
            }
            .onEnded { _ in finish() }
    }

    private func rotate(center: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let start = adjusting ?? begin(.rotate(from: rotation, start: value.startLocation, center: center))
                guard case .rotate(let from, let origin, let middle) = start else { return }
                let turned = angle(value.location, about: middle) - angle(origin, about: middle)
                model.setImageRotation(from + turned, of: placement.imageID)
            }
            .onEnded { _ in finish() }
    }

    private var move: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let start = adjusting ?? begin(.move(from: image?.offset ?? .zero))
                guard case .move(let from) = start else { return }
                let canvas = Layout.composition(for: model.document).size
                let offset = ImageOffset(
                    x: from.x + Double(value.translation.width / k) / Double(max(canvas.width, 1)),
                    y: from.y + Double(value.translation.height / k) / Double(max(canvas.height, 1)))
                model.setImageOffset(offset, of: placement.imageID)
            }
            .onEnded { _ in finish() }
    }

    private func begin(_ start: Adjusting) -> Adjusting {
        adjusting = start
        model.beginGesture()
        return start
    }

    /// Ends the drag as one undo step. A resize or a turn can slide a moved card back onto the canvas, so its move is
    /// held again, and the next drag on the grip starts where the card is.
    private func finish() {
        guard let finished = adjusting else { return }
        adjusting = nil
        switch finished {
        case .resize, .rotate:
            if let offset = image?.offset, offset != .zero { model.setImageOffset(offset, of: placement.imageID) }
        case .move:
            break
        }
        model.endGesture()
    }

    /// One VoiceOver step, as one undo step.
    private func step(_ change: () -> Void) {
        model.beginGesture()
        change()
        model.endGesture()
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    private func angle(_ point: CGPoint, about center: CGPoint) -> Double {
        Double(atan2(point.y - center.y, point.x - center.x))
    }
}
