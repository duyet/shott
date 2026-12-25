import SwiftUI
import UIKit

struct Checkerboard: View {
    var tile: CGFloat = 9

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Self.base))
            // A zoomed canvas can be laid out with a negative or empty size for a frame, and a range then traps.
            guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return }
            var squares = Path()
            for row in 0..<Int((size.height / tile).rounded(.up)) {
                for column in 0..<Int((size.width / tile).rounded(.up)) where (row + column).isMultiple(of: 2) {
                    squares.addRect(
                        CGRect(x: CGFloat(column) * tile, y: CGFloat(row) * tile, width: tile, height: tile))
                }
            }
            context.fill(squares, with: .color(Self.square))
        }
        .accessibilityHidden(true)
    }

    private static let base = Color(light: 0xFFFFFF, dark: 0x332D2A)
    private static let square = Color(light: 0xEFE8E4, dark: 0x443D39)
}

struct EditorCanvas: View {
    let model: EditorModel
    var cover: CGFloat = 0

    @Environment(\.displayScale) private var displayScale
    @State private var zoom: CGFloat = 1
    @State private var zoomAtGestureStart: CGFloat?
    @State private var pan: CGSize = .zero
    @State private var panAtGestureStart: CGSize?
    @State private var isTwoFingerPanning = false
    @State private var showsZoomChip = false
    @State private var zoomChipTask: Task<Void, Never>?
    /// The area-driven preview budget, delayed until the canvas size stops changing.
    @State private var resolutionTask: Task<Void, Never>?
    @State private var panBeforeTyping: CGSize?
    @State private var holdMenuSize: CGSize?
    /// How much of the canvas a docked keyboard covers, in points. Zero when the keyboard is away or floating.
    @State private var keyboardOverlap: CGFloat = 0
    @State private var heldFit = HandleFit()
    /// The canvas area a touch began in, kept until it ends.
    @State private var heldArea: CGSize?
    @GestureState private var isTouching = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let margin: CGFloat = 24
    /// Past this zoom the preview is rendered at full resolution so real pixels show. During a drag it is held to
    /// `gestureDetail` times the screen's pixels and comes back to full size when the drag ends.
    private static let fullResolutionZoom: CGFloat = 1.5
    private static let gestureDetail = 2

    var body: some View {
        GeometryReader { geometry in
            laidOut(geometry)
        }
        // The crop view is another picture, so the zoom starts over. Hide, Draw and Text keep it.
        .onChange(of: model.isCropping) {
            withAnimation(reduceMotion ? nil : .snappy) {
                zoom = 1
                pan = .zero
            }
        }
        // The keyboard covers the canvas instead of shrinking it (TestFlight #68). The padding is the covered
        // strip, so the picture re-fits in the room above the keyboard. The reader sits outside the padding and
        // keeps measuring the whole canvas, or the two would chase each other.
        .padding(.bottom, model.isEditingText ? keyboardOverlap : 0)
        .motion(.snappy, value: model.isEditingText ? keyboardOverlap : 0)
        .background {
            KeyboardOverlapReader { overlap in
                if abs(overlap - keyboardOverlap) > 0.5 { keyboardOverlap = overlap }
            }
        }
    }

    /// The picture, its gestures and the hold, in the canvas the bars leave. Its own function, so the modifier chain
    /// stays short enough to type-check.
    @ViewBuilder
    private func laidOut(_ geometry: GeometryProxy) -> some View {
        // While a finger is down the area it started in is kept, so a dock that grows under the gesture
        // (a mark picked opens its tray) cannot move the picture out from under it.
        let screen = geometry.size
        let area = isHoldingFit ? (heldArea ?? screen) : screen
        let live = handleFit(area: area)
        let fit = isHoldingFit ? heldFit : live
        let lift = fit.lift
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { model.tapMargin() }
                .accessibilityHidden(true)
            if let preview = model.preview {
                fittedPicture(preview, area: area, fit: fit, lift: lift)
            } else {
                ProgressView()
                    .controlSize(.large)
            }
            holdMenuLayer(area: area, lift: lift)
        }
        .frame(width: area.width, height: area.height)
        .clipped()
        .contentShape(Rectangle())
        .overlay(alignment: .top) { zoomChip(area: area) }
        .motion(.snappy(duration: 0.2), value: showsZoomChip)
        // Simultaneous, so a pinch still zooms while the image takes drags to draw boxes, lines and notes. The
        // crop handles keep the picture still.
        .simultaneousGesture(zoomGestures(area: area), including: model.isCropping ? .subviews : .all)
        .gesture(
            TwoFingerPan { translation in
                isTwoFingerPanning = true
                pan = clampedPan(
                    CGSize(width: pan.width + translation.width, height: pan.height + translation.height),
                    area: area)
            } onEnd: {
                isTwoFingerPanning = false
            }
        )
        // A UIKit recognizer, which SwiftUI attaches only through `gesture`; its delegate lets it run beside the
        // pinch and the two-finger pan.
        .gesture(TwoFingerTap { model.undoByTwoFingerTap() })
        // No `including:` here: this recognizer is not a `Gesture`, and `openHoldWhileTool` ignores it unless a
        // tool that wants the hold is open.
        .gesture(
            StillHold { start in
                openHoldWhileTool(at: start, area: area, lift: lift)
            }
        )
        .onAppear {
            updatePreviewResolution(area)
            heldFit = live
        }
        .onChange(of: live) { _, new in
            if !isHoldingFit { heldFit = new }
        }
        .onChange(of: isHoldingFit) { _, holding in
            heldArea = holding ? screen : nil
            if !holding { heldFit = live }
        }
        .onChange(of: cover) {
            withAnimation(reduceMotion ? nil : .snappy) { pan = clampedPan(pan, area: area) }
        }
        .onChange(of: area) {
            schedulePreviewResolution(area)
            keepTypedNoteInView(area: area)
        }
        .onChange(of: model.editingTextID) { _, id in
            if id != nil {
                if panBeforeTyping == nil { panBeforeTyping = pan }
                keepTypedNoteInView(area: area)
            } else if let before = panBeforeTyping {
                panBeforeTyping = nil
                withAnimation(reduceMotion ? nil : .snappy) { pan = clampedPan(before, area: area) }
            }
        }
        .onChange(of: zoom > Self.fullResolutionZoom) { updatePreviewResolution(area) }
    }

    /// The fitted picture and the touches on it. Its own function, so the modifier chain type-checks.
    private func fittedPicture(_ preview: CGImage, area: CGSize, fit: HandleFit, lift: CGFloat) -> some View {
        let fitted = fittedSize(of: preview, in: area)
        let touchActivates = model.document.images.count > 1 && !model.isCropping
        return Image(preview, scale: 1, label: Text(canvasLabel))
            .resizable()
            .interpolation(zoom > 4 && isFullSize(preview) ? .none : .high)
            .frame(width: fitted.width, height: fitted.height)
            // On the image only: an identifier on a container replaces its children's, and the boxes
            // and handles need their own.
            .accessibilityValue(zoomValue)
            .accessibilityHint("Swipe up or down to zoom")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(zoomBy: 1.5, area: area)
                case .decrement: step(zoomBy: 1 / 1.5, area: area)
                @unknown default: break
                }
            }
            .accessibilityDirectionActions("Pan") { step in
                panStep(CGSize(width: -step.width, height: -step.height), area: area)
            }
            .accessibilityIdentifier("editor.canvas")
            .background { Checkerboard() }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.4 : 0.12), radius: 18, y: 8)
            .overlay {
                LiftedMarkView(model: model, preview: preview, composition: shownComposition, fitted: fitted)
            }
            .overlay { activeRing(fitted: fitted) }
            .overlay { toolOverlay(fitted: fitted, knobInside: fit.knobInside) }
            // At touch down, so a drag that starts on another screenshot already draws on it.
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .updating($isTouching) { _, touching, _ in touching = true }
                    .onChanged { value in
                        guard value.translation == .zero else { return }
                        activateImage(at: value.startLocation, fitted: fitted, knobInside: fit.knobInside)
                    },
                including: touchActivates ? .all : .subviews
            )
            .scaleEffect(zoom)
            .offset(pan)
            // A transform, so the dock coming up lays nothing out again.
            .offset(y: lift)
            .motion(.snappy, value: cover)
            .motion(.snappy, value: model.selection)
            .motion(.snappy, value: fit)
    }

    /// A still finger opens the hold menu while Backdrop, Draw, Arrow or Text is open. Hide already does, and Crop
    /// keeps its handles. TestFlight #69.
    private var holdsDuringTool: Bool {
        switch model.panel {
        case .backdrop, .draw, .arrow, .text: true
        case .redact, .crop, nil: false
        }
    }

    /// Waits while the picture on screen is not the edit's layout: the finger is mapped through the preview, and the
    /// menu hits the edit.
    private func openHoldWhileTool(at start: CGPoint, area: CGSize, lift: CGFloat) {
        guard holdsDuringTool, model.holdMenu == nil, !model.isEditingText, !isTwoFingerPanning,
            layoutIsShown, let preview = model.preview
        else { return }
        let fitted = fittedSize(of: preview, in: area)
        let point = canvasPoint(ofScreen: start, fitted: fitted, area: area, lift: lift)
        let pixelsPerPoint =
            Double(shownComposition.size.width) / Double(max(fitted.width, 1)) / Double(max(zoom, 0.0001))
        model.openHoldMenu(atCanvas: point, pixelsPerPoint: pixelsPerPoint)
    }

    /// The inverse of `onScreen`, plus the dock's lift, which the gesture's view has and `onScreen` does not.
    private func canvasPoint(ofScreen point: CGPoint, fitted: CGSize, area: CGSize, lift: CGFloat) -> CGPoint {
        let local = CGPoint(
            x: fitted.width / 2 + (point.x - area.width / 2 - pan.width) / max(zoom, 0.0001),
            y: fitted.height / 2 + (point.y - lift - area.height / 2 - pan.height) / max(zoom, 0.0001))
        let k = fitted.width / CGFloat(max(shownComposition.size.width, 1))
        return CGPoint(x: local.x / max(k, 0.0001), y: local.y / max(k, 0.0001))
    }

    /// The layout of the picture on screen, from the document the shown preview was rendered from. The ring, the
    /// overlays and the bars are laid out from it, so they stay on the picture while a newer render is in flight.
    private var shownComposition: Composition {
        Layout.composition(
            for: model.previewDocument ?? model.document,
            holding: model.previewDocument == nil ? model.compositionHold : model.previewHold)
    }

    /// Whether the picture on screen has the edit's layout. Boxes, lines, arrows and notes map touches through the
    /// edit's crop and turn, so they wait out the render after a layout, crop or turn change.
    private var layoutIsShown: Bool {
        guard let shown = model.previewDocument else { return true }
        return Layout.composition(for: shown) == Layout.composition(for: model.document)
    }

    private func activePlacement(fitted: CGSize) -> (placement: Placement, scale: CGFloat)? {
        guard !model.isCropping else { return nil }
        let composition = shownComposition
        guard let placement = composition.placement(of: model.document.activeImageID) else { return nil }
        return (placement, fitted.width / CGFloat(max(composition.size.width, 1)))
    }

    /// The crop handles, the backdrop's move handle or the marks of the open tool, over the picture. A function of its
    /// own, so the picture's modifier chain stays short enough to type-check.
    @ViewBuilder
    private func toolOverlay(fitted: CGSize, knobInside: Bool) -> some View {
        ZStack {
            toolMarks(fitted: fitted)
            if showsImageHandles, let active = activePlacement(fitted: fitted) {
                ImageHandlesOverlay(
                    model: model, placement: active.placement, k: active.scale, fitted: fitted, zoom: zoom,
                    knobInside: knobInside)
            }
        }
    }

    /// The handles that resize, turn and move the active screenshot of several (`ImageHandlesOverlay`): with no tool
    /// open, in Backdrop, or after a hold on the picture while another tool is open (`handlesWhileTool`). Never while
    /// something is picked or typed, or the picture is zoomed in.
    private var showsImageHandles: Bool {
        let toolAllows = model.panel == nil || model.panel == .backdrop || model.handlesWhileTool
        return model.isImageFocused && model.document.images.count > 1 && !model.isCropping && toolAllows
            && model.selection == nil && !model.isEditingText && model.holdMenu == nil && zoom <= 1
    }

    @ViewBuilder
    private func toolMarks(fitted: CGSize) -> some View {
        if model.isCropping {
            CropOverlay(model: model, displaySize: fitted)
        } else if model.panel == .backdrop, model.document.backdrop != nil {
            BackdropMoveOverlay(model: model, displaySize: fitted)
                .allowsHitTesting(zoom <= 1)
        } else if model.drawsOnImage {
            let isShown = layoutIsShown
            drawingOverlays(fitted: fitted)
                .opacity(isShown ? 1 : 0)
                .allowsHitTesting(isShown)
        }
    }

    @ViewBuilder
    private func holdMenuLayer(area: CGSize, lift: CGFloat) -> some View {
        ZStack {
            if let menu = model.holdMenu, let preview = model.preview {
                let fitted = fittedSize(of: preview, in: area)
                let finger = screenPoint(ofCanvas: menu.canvasPoint, fitted: fitted, area: area)
                let size = holdMenuSize ?? HoldMenuView.estimatedSize(items: menu.items.count)
                let frame = HoldMenuView.frame(
                    size: size, finger: CGPoint(x: finger.x, y: finger.y + lift), area: area, cover: cover)
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { model.closeHoldMenu() }
                    .accessibilityElement()
                    .accessibilityLabel("Close menu")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { model.closeHoldMenu() }
                    .accessibilityIdentifier("hold.close")
                    .transition(.identity)
                HoldMenuView(model: model, menu: menu)
                    .onGeometryChange(for: CGSize.self) {
                        $0.size
                    } action: {
                        holdMenuSize = $0
                    }
                    .position(x: frame.midX, y: frame.midY)
                    .motionTransition(
                        .scale(
                            scale: 0.3,
                            anchor: UnitPoint(
                                x: finger.x / max(area.width, 1), y: (finger.y + lift) / max(area.height, 1))
                        )
                        .combined(with: .opacity)
                    )
            }
        }
        .frame(width: area.width, height: area.height)
        .motion(.spring(duration: 0.28, bounce: 0.3), value: model.holdMenu?.id)
        .sensoryFeedback(.impact(weight: .light), trigger: model.holdMenu?.id) { _, opened in opened != nil }
    }

    private func screenPoint(ofCanvas point: CGPoint, fitted: CGSize, area: CGSize) -> CGPoint {
        let k = fitted.width / CGFloat(max(shownComposition.size.width, 1))
        return onScreen(CGPoint(x: point.x * k, y: point.y * k), fitted: fitted, area: area)
    }

    @ViewBuilder
    private func activeRing(fitted: CGSize) -> some View {
        if model.isImageFocused, shownComposition.placements.count > 1, let active = activePlacement(fitted: fitted) {
            let placement = active.placement
            let k = active.scale
            let card = placement.cardRect
            RoundedRectangle(cornerRadius: max(min(card.width, card.height) * k * 0.05, 4), style: .continuous)
                .strokeBorder(Theme.accent, lineWidth: 3)
                .padding(-4)
                .frame(width: card.width * k, height: card.height * k)
                .rotationEffect(.radians(placement.rotation))
                .position(x: card.midX * k, y: card.midY * k)
                .frame(width: fitted.width, height: fitted.height)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// A touch on another screenshot makes it the one the tools act on. A touch on a mark of the active screenshot
    /// that lies over another one keeps the active one, so the mark can be picked and moved.
    private func activateImage(at point: CGPoint, fitted: CGSize, knobInside: Bool) {
        guard model.document.images.count > 1, !model.isCropping else { return }
        // A handle of the active screenshot can lie over another one, and its drag acts on the active one.
        if showsImageHandles, isOnImageHandle(point, fitted: fitted, knobInside: knobInside) { return }
        let composition = shownComposition
        let k = CGFloat(composition.size.width) / max(fitted.width, 1)
        let canvasPoint = CGPoint(x: point.x * k, y: point.y * k)
        // A touch on the backdrop, off every screenshot, lets go of the ring and handles.
        guard let under = composition.placement(at: canvasPoint) else {
            model.unfocusImage()
            return
        }
        model.focusImage()
        guard under.imageID != model.document.activeImageID else { return }
        if let active = composition.placement(of: model.document.activeImageID) {
            let pixelsPerPoint = Double(k / zoom / CGFloat(max(active.scale, 0.0001)))
            if model.activeMarkTouches(canvasPoint: canvasPoint, pixelsPerPoint: pixelsPerPoint) { return }
        }
        model.activateImage(under.imageID)
    }

    private func isOnImageHandle(_ point: CGPoint, fitted: CGSize, knobInside: Bool) -> Bool {
        guard let active = activePlacement(fitted: fitted) else { return false }
        let geometry = ImageHandleGeometry(
            placement: active.placement, k: active.scale, zoom: zoom, knobInside: knobInside)
        return geometry.handle(at: point, among: ImageHandlesOverlay.handles(for: model)) != nil
    }

    @ViewBuilder
    private func drawingOverlays(fitted: CGSize) -> some View {
        let frame = imageFrame(in: fitted)
        let rotation = activePlacement(fitted: fitted)?.placement.rotation ?? 0
        let hasSecondFinger = zoomAtGestureStart != nil || isTwoFingerPanning
        ZStack {
            if model.panel == nil || model.panel == .redact {
                SelectionOverlay(
                    model: model, displaySize: fitted, imageFrame: frame, zoom: zoom,
                    hasSecondFinger: hasSecondFinger)
            }
            // With no tool open one layer takes the touches on every line, arrow and note, so the one drawn on top
            // wins whatever its kind. The overlays over it keep the picked mark's handles and the note being typed in.
            if model.panel == nil {
                MarkTouchOverlay(
                    model: model, displaySize: fitted, imageFrame: frame, zoom: zoom,
                    hasSecondFinger: hasSecondFinger)
            }
            if model.panel == nil || model.panel == .draw {
                StrokeOverlay(
                    model: model, displaySize: fitted, imageFrame: frame, zoom: zoom,
                    hasSecondFinger: hasSecondFinger)
            }
            if model.panel == nil || model.panel == .arrow {
                ArrowOverlay(
                    model: model, displaySize: fitted, imageFrame: frame, zoom: zoom,
                    hasSecondFinger: hasSecondFinger)
            }
            if model.panel == nil || model.panel == .text {
                NoteOverlay(
                    model: model, displaySize: fitted, imageFrame: frame, zoom: zoom,
                    hasSecondFinger: hasSecondFinger)
            }
        }
        .rotationEffect(
            .radians(rotation),
            anchor: UnitPoint(x: frame.midX / max(fitted.width, 1), y: frame.midY / max(fitted.height, 1)))
    }

    private var canvasLabel: String {
        let size = model.outputSize
        let hidden = model.document.activeImage.redactions.count
        let areas = hidden == 0 ? "no hidden areas" : hidden == 1 ? "1 hidden area" : "\(hidden) hidden areas"
        let drawn = model.document.activeImage.arrows.count
        let arrows = drawn == 0 ? "" : drawn == 1 ? ", 1 arrow" : ", \(drawn) arrows"
        let written = model.document.activeImage.texts.count
        let notes = written == 0 ? "" : written == 1 ? ", 1 text" : ", \(written) texts"
        let lined = model.document.activeImage.strokes.count
        let lines = lined == 0 ? "" : lined == 1 ? ", 1 line" : ", \(lined) lines"
        return "Edited screenshot, \(size.width) by \(size.height) pixels, \(areas)\(lines)\(arrows)\(notes)"
    }

    private func step(zoomBy factor: CGFloat, area: CGSize) {
        zoom = zoomRange(area: area).clamped(zoom * factor)
        pan = clampedPan(pan, area: area)
    }

    private var zoomValue: String {
        if zoom > 1 { return "Zoomed \(Int(zoom.rounded())) times" }
        if zoom < 1 { return "Zoomed out to \(Int((zoom * 100).rounded())) percent" }
        return ""
    }

    private func zoomRange(area: CGSize) -> ZoomRange {
        guard let preview = model.preview else { return ZoomRange(pointsPerPixel: 1) }
        let fitted = fittedSize(of: preview, in: area)
        let full = Renderer.outputSize(canvas: shownComposition.size)
        return ZoomRange(pointsPerPixel: fitted.width / CGFloat(max(full.width, 1)))
    }

    @ViewBuilder
    private func zoomChip(area: CGSize) -> some View {
        if showsZoomChip {
            Button {
                withAnimation(reduceMotion ? nil : .snappy) {
                    zoom = 1
                    pan = clampedPan(.zero, area: area)
                }
                showsZoomChip = false
            } label: {
                Text(verbatim: "\(Int((zoom * 100).rounded()))%")
                    .monospacedDigit()
            }
            .buttonStyle(CapsuleButtonStyle(kind: .card))
            .accessibilityLabel("Zoom \(Int((zoom * 100).rounded())) percent")
            .accessibilityHint("Fits the picture")
            .accessibilityIdentifier("editor.zoom")
            .padding(.top, 28)
            .motionTransition(.opacity)
        }
    }

    private func hideZoomChipSoon() {
        zoomChipTask?.cancel()
        zoomChipTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            showsZoomChip = false
        }
    }

    private func panStep(_ direction: CGSize, area: CGSize) {
        let moved = CGSize(
            width: pan.width + direction.width * area.width / 4,
            height: pan.height + direction.height * area.height / 4)
        pan = clampedPan(moved, area: area)
    }

    /// The box around a rect of the active screenshot's turned frame on screen, through its placement, so a resized or
    /// turned screenshot's box is where it is drawn.
    private func boxFrame(_ rect: PixelRect, fitted: CGSize, area: CGSize) -> CGRect {
        let composition = shownComposition
        let k = fitted.width / CGFloat(max(composition.size.width, 1))
        let local: CGRect
        if let placement = composition.placement(of: model.document.activeImageID) {
            let r = rect.cgRect
            let corners = [
                CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY),
                CGPoint(x: r.minX, y: r.maxY),
            ].map { placement.canvasPoint(of: $0) }
            let xs = corners.map { $0.x * k }, ys = corners.map { $0.y * k }
            local = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        } else {
            let image = imageFrame(in: fitted)
            let crop = Layout.effectiveCrop(model.document.activeImage)
            local = SelectionGeometry.displayRect(rect, displaySize: image.size, crop: crop)
                .offsetBy(dx: image.minX, dy: image.minY)
        }
        let a = onScreen(CGPoint(x: local.minX, y: local.minY), fitted: fitted, area: area)
        let b = onScreen(CGPoint(x: local.maxX, y: local.maxY), fitted: fitted, area: area)
        return CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)
    }

    /// A point on the fitted picture, where it shows in the canvas before the dock's lift.
    private func onScreen(_ local: CGPoint, fitted: CGSize, area: CGSize) -> CGPoint {
        CGPoint(
            x: area.width / 2 + (local.x - fitted.width / 2) * zoom + pan.width,
            y: area.height / 2 + (local.y - fitted.height / 2) * zoom + pan.height)
    }

    private func pickedFrame(fitted: CGSize, area: CGSize) -> CGRect? {
        guard layoutIsShown else { return nil }
        if let selected = model.selectedRedaction {
            return boxFrame(selected.rect, fitted: fitted, area: area)
        }
        if let arrow = model.selectedArrow {
            return boxFrame(pixelRect(arrow.bounds), fitted: fitted, area: area)
        }
        let size = model.document.activeImage.orientedSize
        let shortSide = Double(min(size.width, size.height))
        if let stroke = model.selectedStroke {
            return boxFrame(
                pixelRect(StrokeGeometry.bounds(of: stroke, shortSide: shortSide)), fitted: fitted, area: area)
        }
        if let note = model.selectedText {
            return boxFrame(pixelRect(TextNoteLayout(note, shortSide: shortSide).bounds), fitted: fitted, area: area)
        }
        if showsImageHandles, let active = activePlacement(fitted: fitted) {
            // The knob is left out: it takes whichever side of the top edge shows once the picture has moved.
            let geometry = ImageHandleGeometry(placement: active.placement, k: active.scale, zoom: zoom)
            let spots = ImageHandlesOverlay.handles(for: model).filter { $0 != .rotate }
                .map { onScreen(geometry.point(of: $0), fitted: fitted, area: area) }
            guard let first = spots.first else { return nil }
            return spots.reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
        }
        return nil
    }

    /// Where the picture sits and which way the active screenshot's turn knob points. Both hold still from a touch
    /// down to the end of its drag (`heldFit`), so a handle never slides out from under the finger.
    private struct HandleFit: Equatable {
        var lift: CGFloat = 0
        var knobInside = false
    }

    private var isHoldingFit: Bool { isTouching || model.isGesturing }

    /// The knob sits on its stem above the card while its whole touch area shows: below the output size, beside the
    /// canvas's edges and above the dock. Otherwise its stem points into the card.
    private func handleFit(area: CGSize) -> HandleFit {
        let lift = dockLift(area: area)
        guard showsImageHandles, let preview = model.preview else { return HandleFit(lift: lift) }
        let fitted = fittedSize(of: preview, in: area)
        guard let active = activePlacement(fitted: fitted) else { return HandleFit(lift: lift) }
        let geometry = ImageHandleGeometry(placement: active.placement, k: active.scale, zoom: zoom)
        let knob = onScreen(geometry.point(of: .rotate), fitted: fitted, area: area)
        let reach = ImageHandleGeometry.reach
        let shows = CGRect(
            x: reach, y: Self.margin + reach, width: area.width - 2 * reach,
            height: area.height - cover - Self.margin - 2 * reach)
        return HandleFit(lift: lift, knobInside: !shows.contains(CGPoint(x: knob.x, y: knob.y + lift)))
    }

    /// How far the picture moves up while the dock is over its lower part. What is picked, or the handles of the
    /// active screenshot of several, stays in view: when it would sit under the dock the picture moves up just enough,
    /// and no further than the dock is tall. While cropping the picture is fitted above the dock instead, so it moves
    /// up by half the dock to sit in that room.
    private func dockLift(area: CGSize) -> CGFloat {
        guard cover > 0, let preview = model.preview else { return 0 }
        if model.isCropping { return -cover / 2 }
        guard let picked = pickedFrame(fitted: fittedSize(of: preview, in: area), area: area) else { return 0 }
        let room = max(area.height - cover, 2 * Self.margin + 1)
        return max(min(Self.shift(picked.minY, picked.maxY, within: room), 0), -cover)
    }

    /// The padding above brings the canvas up to the keyboard, so the fitted picture shows whole there. Zoomed in, the
    /// note whose words are typed might be off screen, so the picture pans until the note's box is inside the canvas,
    /// or centered when it is bigger. The pan from before the typing comes back when it ends.
    private func keepTypedNoteInView(area: CGSize) {
        guard zoom > 1, let preview = model.preview, let id = model.editingTextID,
            let note = model.document.activeImage.texts.first(where: { $0.id == id })
        else { return }
        let fitted = fittedSize(of: preview, in: area)
        let size = model.document.activeImage.orientedSize
        let bounds = TextNoteLayout(note, shortSide: Double(min(size.width, size.height))).bounds
        let box = boxFrame(pixelRect(bounds), fitted: fitted, area: area)
        // The dock's own lift covers the room it takes, so the pan answers only for the canvas itself.
        let shift = CGSize(
            width: Self.shift(box.minX, box.maxX, within: area.width),
            height: Self.shift(box.minY, box.maxY, within: area.height))
        guard shift != .zero else { return }
        withAnimation(reduceMotion ? nil : .snappy) {
            pan = clampedPan(CGSize(width: pan.width + shift.width, height: pan.height + shift.height), area: area)
        }
    }

    private static func shift(_ low: CGFloat, _ high: CGFloat, within length: CGFloat) -> CGFloat {
        if high - low > length - 2 * margin { return length / 2 - (low + high) / 2 }
        if low < margin { return margin - low }
        if high > length - margin { return length - margin - high }
        return 0
    }

    private func pixelRect(_ bounds: CGRect) -> PixelRect {
        let x = Int(bounds.minX.rounded(.down))
        let y = Int(bounds.minY.rounded(.down))
        return PixelRect(
            x: x, y: y, width: max(Int(bounds.maxX.rounded(.up)) - x, 1),
            height: max(Int(bounds.maxY.rounded(.up)) - y, 1))
    }

    private func imageFrame(in displaySize: CGSize) -> CGRect {
        guard !model.isCropping else { return CGRect(origin: .zero, size: displaySize) }
        let composition = shownComposition
        guard let placement = composition.placement(of: model.document.activeImageID) else {
            return CGRect(origin: .zero, size: displaySize)
        }
        return SelectionGeometry.imageFrame(
            canvas: composition.size, imageRect: placement.imageRect, displaySize: displaySize)
    }

    /// Whether the preview has every pixel of its render, so a deep zoom shows them square. The smaller preview of a
    /// drag is smoothed instead, so it never looks pixelated.
    private func isFullSize(_ preview: CGImage) -> Bool {
        let full = Renderer.outputSize(canvas: shownComposition.size)
        return preview.width >= full.width && preview.height >= full.height
    }

    private func fittedSize(of image: CGImage, in area: CGSize) -> CGSize {
        let height = model.isCropping ? area.height - cover : area.height
        let available = CGSize(
            width: max(area.width - 2 * Self.margin, 1), height: max(height - 2 * Self.margin, 1))
        let scale = min(available.width / CGFloat(image.width), available.height / CGFloat(image.height))
        return CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
    }

    private func clampedPan(_ proposed: CGSize, area: CGSize) -> CGSize {
        guard let preview = model.preview else { return .zero }
        let fitted = fittedSize(of: preview, in: area)
        let limitX = zoom > 1 ? max(0, (fitted.width * zoom - area.width) / 2 + Self.margin) : 0
        let limitY = zoom > 1 ? max(0, (fitted.height * zoom - area.height) / 2 + Self.margin) : 0
        let up = model.isCropping ? 0 : cover
        guard zoom > 1 || up > 0 else { return .zero }
        return CGSize(
            width: min(max(proposed.width, -limitX), limitX),
            height: min(max(proposed.height, -limitY - up), limitY))
    }

    /// The dock, the tray and the keyboard animate the canvas height. Each frame would be a new budget and a new
    /// render, and the picture only needs the size it settles at.
    private func schedulePreviewResolution(_ area: CGSize) {
        resolutionTask?.cancel()
        resolutionTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            updatePreviewResolution(area)
        }
    }

    private func updatePreviewResolution(_ area: CGSize) {
        let screenPixels = Int((max(area.width, area.height) * displayScale).rounded(.up))
        model.previewMaxPixel = zoom > Self.fullResolutionZoom ? nil : screenPixels
        model.previewGestureMaxPixel = Self.gestureDetail * screenPixels
    }

    private func zoomGestures(area: CGSize) -> some Gesture {
        let magnify = MagnifyGesture()
            .onChanged { value in
                let start = zoomAtGestureStart ?? zoom
                zoomAtGestureStart = start
                zoom = zoomRange(area: area).rubberBanded(start * value.magnification)
                pan = clampedPan(pan, area: area)
                zoomChipTask?.cancel()
                showsZoomChip = true
            }
            .onEnded { _ in
                zoomAtGestureStart = nil
                withAnimation(reduceMotion ? nil : .snappy) {
                    zoom = zoomRange(area: area).clamped(zoom)
                    pan = clampedPan(pan, area: area)
                }
                hideZoomChipSoon()
            }
        let drag = DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard zoom > 1, !model.drawsOnImage else { return }
                let start = panAtGestureStart ?? pan
                panAtGestureStart = start
                pan = clampedPan(
                    CGSize(
                        width: start.width + value.translation.width,
                        height: start.height + value.translation.height), area: area)
            }
            .onEnded { _ in
                panAtGestureStart = nil
            }
        let doubleTap = SpatialTapGesture(count: 2)
            .onEnded { tap in
                // While a note is typed in, a double tap on it selects a word, and the picture stays where it is.
                guard !model.isEditingText else { return }
                // The first tap of the two may have hidden a word.
                model.takeBackWordTap()
                withAnimation(reduceMotion ? nil : .snappy) {
                    if zoom != 1 {
                        zoom = 1
                        pan = .zero
                    } else {
                        zoom = 2
                        pan = clampedPan(
                            CGSize(
                                width: 2 * pan.width - (tap.location.x - area.width / 2),
                                height: 2 * pan.height - (tap.location.y - area.height / 2)), area: area)
                    }
                }
            }
        return SimultaneousGesture(SimultaneousGesture(magnify, drag), doubleTap)
    }

    /// A tap for a tool on the canvas. It waits for a double tap to fail, so the double tap that zooms leaves no note
    /// or dot behind. The wait is the system's own double-tap window, the same one `zoomGestures` uses.
    static func singleTap(_ action: @escaping (CGPoint) -> Void) -> some Gesture {
        SpatialTapGesture(count: 2).onEnded { _ in }
            .exclusively(before: SpatialTapGesture().onEnded { action($0.location) })
    }
}

extension View {
    func accessibilityDirectionActions(_ verb: String = "Move", step: @escaping (CGSize) -> Void) -> some View {
        accessibilityAction(named: "\(verb) left") { step(CGSize(width: -1, height: 0)) }
            .accessibilityAction(named: "\(verb) right") { step(CGSize(width: 1, height: 0)) }
            .accessibilityAction(named: "\(verb) up") { step(CGSize(width: 0, height: -1)) }
            .accessibilityAction(named: "\(verb) down") { step(CGSize(width: 0, height: 1)) }
    }
}

/// SwiftUI's drag cannot ask for two touches. Reports how far the fingers moved since the last call.
private struct TwoFingerPan: UIGestureRecognizerRepresentable {
    let onPan: (CGSize) -> Void
    let onEnd: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.minimumNumberOfTouches = 2
        recognizer.maximumNumberOfTouches = 2
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            let moved = recognizer.translation(in: nil)
            recognizer.setTranslation(.zero, in: nil)
            onPan(CGSize(width: moved.x, height: moved.y))
        default:
            onEnd()
        }
    }
}

/// A tap with two fingers. SwiftUI's tap cannot ask for two touches.
private struct TwoFingerTap: UIGestureRecognizerRepresentable {
    let action: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer {
        let recognizer = UITapGestureRecognizer()
        recognizer.numberOfTouchesRequired = 2
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UITapGestureRecognizer, context: Context) {
        if recognizer.state == .ended { action() }
    }
}

/// A still finger for half a second. It runs beside the tool's drag and does not delay or cancel that drag, so a
/// moving finger still draws. `allowableMovement` is the tap slop: past it, this hold fails and the tool keeps the
/// finger.
private struct StillHold: UIGestureRecognizerRepresentable {
    let onHold: (CGPoint) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.5
        recognizer.allowableMovement = SelectionGeometry.tapSlop
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delaysTouchesEnded = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        guard recognizer.state == .began else { return }
        onHold(recognizer.location(in: recognizer.view))
    }
}

/// How many points of this view a docked keyboard covers. A floating keyboard, or one that does not reach the bottom,
/// reports zero: only a keyboard sitting on the bottom edge should lift the picture.
private struct KeyboardOverlapReader: UIViewRepresentable {
    var onChange: (CGFloat) -> Void

    func makeUIView(context: Context) -> KeyboardOverlapView {
        let view = KeyboardOverlapView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: KeyboardOverlapView, context: Context) {
        view.onChange = onChange
    }
}

private final class KeyboardOverlapView: UIView {
    var onChange: ((CGFloat) -> Void)?
    private var keyboardFrame: CGRect?
    private var last: CGFloat = -1
    private var observing = false

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { keyboardFrame = nil }
        startObserving()
        report()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        report()
    }

    private func startObserving() {
        guard !observing else { return }
        observing = true
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(keyboardChanged), name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil)
        center.addObserver(
            self, selector: #selector(keyboardChanged), name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    /// Notifications arrive off the view's actor. The frame is plain data, so the hop back is the only shared state.
    @objc nonisolated private func keyboardChanged(_ note: Notification) {
        let hidden = note.name == UIResponder.keyboardWillHideNotification
        let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
        Task { @MainActor in
            if hidden || frame == nil {
                self.keyboardFrame = nil
            } else {
                self.keyboardFrame = frame
            }
            self.report()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func report() {
        let overlap: CGFloat
        if let keyboardFrame, let window, let scene = window.windowScene, bounds.width > 1, bounds.height > 1 {
            let inWindow = window.convert(keyboardFrame, from: scene.screen.coordinateSpace)
            let hit = bounds.intersection(convert(inWindow, from: window))
            let coversBottom = !hit.isNull && hit.maxY >= bounds.maxY - 1
            overlap = coversBottom ? hit.height : 0
        } else {
            overlap = 0
        }
        let next = overlap.isFinite ? max(0, overlap) : 0
        guard abs(next - last) > 0.5 else { return }
        last = next
        onChange?(next)
    }
}

struct BackdropMoveOverlay: View {
    let model: EditorModel
    let displaySize: CGSize

    @State private var moving: EditorModel.PictureMove?

    private static let space = "backdropMove"

    var body: some View {
        let layout = Layout.composition(for: model.document, holding: model.compositionHold)
        let k = displaySize.width / CGFloat(max(layout.size.width, 1))
        let card = layout.group
        let isSeveral = layout.placements.count > 1
        let frame =
            isSeveral
            ? CGRect(origin: .zero, size: displaySize)
            : CGRect(x: card.minX * k, y: card.minY * k, width: card.width * k, height: card.height * k)
        let isCentered = model.document.backdrop.map { $0.offsetX == 0 && $0.offsetY == 0 } ?? true
        let inPlace = model.document.images.filter { $0.offset == .zero }.count
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .frame(width: frame.width, height: frame.height)
                .accessibilityElement()
                .accessibilityLabel(isSeveral ? "Position of all screenshots" : "Screenshot position")
                .accessibilityValue(isCentered ? "Centered" : "Moved off center")
                .accessibilityHint("Use the actions to move it. Recenter puts it back.")
                .accessibilityDirectionActions { step in slide(dx: step.width, dy: step.height) }
                .position(x: frame.midX, y: frame.midY)
                .gesture(drag(k: k))
            if isSeveral { accessibleImages(layout: layout, k: k) }
        }
        .frame(width: displaySize.width, height: displaySize.height)
        .coordinateSpace(.named(Self.space))
        .sensoryFeedback(.selection, trigger: isCentered) { _, centered in centered && moving != nil }
        .sensoryFeedback(.selection, trigger: inPlace) { before, now in now > before && moving != nil }
    }

    private func drag(k: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
            .onChanged { value in
                guard model.document.backdrop != nil else { return }
                if moving == nil {
                    moving = model.beginPictureMove(
                        atCanvas: CGPoint(x: value.startLocation.x / k, y: value.startLocation.y / k))
                    model.beginGesture()
                }
                guard let moving else { return }
                model.movePicture(
                    moving,
                    byCanvas: CGSize(width: value.translation.width / k, height: value.translation.height / k))
            }
            .onEnded { _ in
                moving = nil
                model.endGesture()
            }
    }

    private func accessibleImages(layout: Composition, k: CGFloat) -> some View {
        let images = model.document.images
        return ForEach(Array(images.enumerated()), id: \.element.id) { index, image in
            accessibleImage(image, index: index, count: images.count, layout: layout, k: k)
        }
    }

    /// One screenshot's element for `accessibleImages`, in a function of its own so the compiler can type-check it.
    @ViewBuilder
    private func accessibleImage(
        _ image: ShotImage, index: Int, count: Int, layout: Composition, k: CGFloat
    ) -> some View {
        if let placement = layout.placement(of: image.id) {
            let card: CGRect = placement.cardRect
            let width: CGFloat = max(card.width * k, 1)
            let height: CGFloat = max(card.height * k, 1)
            let isMoved: Bool = image.offset != .zero
            Color.clear
                .frame(width: width, height: height)
                .accessibilityElement()
                .accessibilityLabel("Position of screenshot \(index + 1) of \(count)")
                .accessibilityValue(isMoved ? "Moved" : "In its place")
                .accessibilityHint("Use the actions to move it. Reset positions puts it back.")
                .accessibilityDirectionActions { step in
                    nudge(image, dx: Double(step.width), dy: Double(step.height))
                }
                .accessibilityIdentifier("backdrop.move.\(index)")
                .position(x: card.midX * k, y: card.midY * k)
                .allowsHitTesting(false)
        }
    }

    private func nudge(_ image: ShotImage, dx: Double, dy: Double) {
        model.beginGesture()
        model.setImageOffset(ImageOffset(x: image.offset.x + dx / 20, y: image.offset.y + dy / 20), of: image.id)
        model.endGesture()
    }

    private func slide(dx: Double, dy: Double) {
        let layout = Layout.composition(for: model.document)
        let card = layout.group
        guard let backdrop = model.document.backdrop, model.document.images.contains(where: { $0.scale != 1 })
        else { return }
        let freeX = Double(layout.size.width) - card.width
        let freeY = Double(layout.size.height) - card.height
        let x = Layout.movedOffset(from: backdrop.offsetX, by: dx * freeX / 10, free: freeX)
        let y = Layout.movedOffset(from: backdrop.offsetY, by: dy * freeY / 10, free: freeY)
        model.beginGesture()
        model.apply {
            $0.backdrop?.offsetX = x
            $0.backdrop?.offsetY = y
        }
        model.endGesture()
    }
}

struct CropOverlay: View {
    let model: EditorModel
    let displaySize: CGSize

    @State private var dragStart: CGRect?

    private var pixelSize: PixelSize { model.document.activeImage.orientedSize }
    private var pointsPerPixel: CGFloat { displaySize.width / CGFloat(pixelSize.width) }

    var body: some View {
        let k = pointsPerPixel
        let crop = model.document.activeImage.crop.cgRect
        let rect = CGRect(x: crop.minX * k, y: crop.minY * k, width: crop.width * k, height: crop.height * k)
        ZStack(alignment: .topLeading) {
            Path { path in
                path.addRect(CGRect(origin: .zero, size: displaySize))
                path.addRect(rect)
            }
            .fill(.black.opacity(0.55), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)

            ThirdsGrid()
                .stroke(.white.opacity(0.55), lineWidth: 0.5)
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
                .allowsHitTesting(false)

            Rectangle()
                .strokeBorder(.white, lineWidth: 1.5)
                .contentShape(Rectangle())
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
                .gesture(drag(.move))
                .accessibilityElement()
                .accessibilityLabel("Crop area")
                .accessibilityValue("\(Int(crop.width)) by \(Int(crop.height)) pixels")
                .accessibilityHint("Swipe up or down to make it bigger or smaller")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: nudgeCrop(.bottomTrailing, dx: 1, dy: 1)
                    case .decrement: nudgeCrop(.bottomTrailing, dx: -1, dy: -1)
                    @unknown default: break
                    }
                }
                .accessibilityDirectionActions { step in nudgeCrop(.move, dx: step.width, dy: step.height) }

            ForEach(CropHandle.corners) { handle in
                CornerHandle(handle: handle)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .position(handle.point(in: rect))
                    .gesture(drag(handle))
            }
        }
        .frame(width: displaySize.width, height: displaySize.height, alignment: .topLeading)
        .sensoryFeedback(.impact(weight: .light), trigger: dragStart == nil)
    }

    private func nudgeCrop(_ handle: CropHandle, dx: CGFloat, dy: CGFloat) {
        let size = pixelSize
        let step = CGFloat(max(size.width, size.height)) / 20
        let rect = CropGeometry.adjust(
            model.document.activeImage.crop.cgRect, handle: handle, by: CGSize(width: dx * step, height: dy * step),
            ratio: model.cropAspect.ratio(for: size),
            bounds: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        model.beginGesture()
        model.apply { $0.activeImage.crop = CropGeometry.pixelRect(rect) }
        model.endGesture()
    }

    private func drag(_ handle: CropHandle) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let start = dragStart ?? model.document.activeImage.crop.cgRect
                if dragStart == nil {
                    dragStart = start
                    model.beginGesture()
                }
                let k = pointsPerPixel
                let size = pixelSize
                let rect = CropGeometry.adjust(
                    start, handle: handle,
                    by: CGSize(width: value.translation.width / k, height: value.translation.height / k),
                    ratio: model.cropAspect.ratio(for: size),
                    bounds: CGRect(x: 0, y: 0, width: size.width, height: size.height))
                model.apply { $0.activeImage.crop = CropGeometry.pixelRect(rect) }
            }
            .onEnded { _ in
                dragStart = nil
                model.endGesture()
            }
    }
}

private struct ThirdsGrid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for fraction in [1.0 / 3.0, 2.0 / 3.0] {
            path.move(to: CGPoint(x: rect.minX + rect.width * fraction, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * fraction, y: rect.maxY))
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * fraction))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * fraction))
        }
        return path
    }
}

private struct CornerHandle: View {
    let handle: CropHandle

    private var rotation: Angle {
        switch handle {
        case .topLeading, .move: .degrees(0)
        case .topTrailing: .degrees(90)
        case .bottomTrailing: .degrees(180)
        case .bottomLeading: .degrees(270)
        }
    }

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 20, y: 40))
            path.addLine(to: CGPoint(x: 20, y: 20))
            path.addLine(to: CGPoint(x: 40, y: 20))
        }
        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
        .frame(width: 44, height: 44)
        .rotationEffect(rotation)
        .shadow(color: .black.opacity(0.35), radius: 2)
        .accessibilityHidden(true)
    }
}
