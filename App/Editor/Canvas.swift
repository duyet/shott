import SwiftUI
import UIKit

/// Shows through the transparent parts of the image only. The screen around the image stays plain.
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

/// The rendered preview, fitted to the free space, with pinch (`ZoomRange`), pan and double-tap zoom. Where one finger
/// draws boxes or arrows, two fingers pan, and a two-finger tap undoes. The canvas keeps its frame: the dock comes up over
/// its lower part (`cover`), and the picture moves up under it only as far as what is picked needs.
struct EditorCanvas: View {
    let model: EditorModel
    /// How much of the canvas the dock covers from the bottom, in points. Zero while the dock is folded away.
    var cover: CGFloat = 0

    @Environment(\.displayScale) private var displayScale
    @State private var zoom: CGFloat = 1
    @State private var zoomAtGestureStart: CGFloat?
    @State private var pan: CGSize = .zero
    @State private var panAtGestureStart: CGSize?
    @State private var isTwoFingerPanning = false
    /// The zoom chip shows during a pinch and for a moment after it.
    @State private var showsZoomChip = false
    @State private var zoomChipTask: Task<Void, Never>?
    /// The pan before a note's words were typed, put back when the typing ends.
    @State private var panBeforeTyping: CGSize?
    /// The hold menu's size as laid out, so it is placed whole on screen.
    @State private var holdMenuSize: CGSize?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Generous, like the system screenshot editor: the image never touches the bars or the screen edge.
    private static let margin: CGFloat = 24
    /// Past this zoom the preview is rendered at full resolution so real pixels show. During a drag it is held to
    /// `gestureDetail` times the screen's pixels and comes back to full size when the drag ends.
    private static let fullResolutionZoom: CGFloat = 1.5
    private static let gestureDetail = 2

    var body: some View {
        GeometryReader { geometry in
            let area = geometry.size
            let lift = dockLift(area: area)
            ZStack {
                // The page around the picture. A tap on it shows the dock or folds it away, as one on bare picture.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { model.tapMargin() }
                    .accessibilityHidden(true)
                if let preview = model.preview {
                    let fitted = fittedSize(of: preview, in: area)
                    let touchActivates = model.document.images.count > 1 && !model.isCropping
                    Image(preview, scale: 1, label: Text(canvasLabel))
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
                        // The mark a drag holds off the preview, under the ring, the outlines and the handles.
                        .overlay {
                            LiftedMarkView(
                                model: model, preview: preview, composition: shownComposition, fitted: fitted)
                        }
                        .overlay { activeRing(fitted: fitted) }
                        .overlay { toolOverlay(fitted: fitted) }
                        // At touch down, so a drag that starts on another screenshot already draws on it.
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    guard value.translation == .zero else { return }
                                    activateImage(at: value.startLocation, fitted: fitted)
                                },
                            including: touchActivates ? .all : .subviews
                        )
                        .scaleEffect(zoom)
                        .offset(pan)
                        // A transform, so the dock coming up lays nothing out again.
                        .offset(y: lift)
                        .motion(.snappy, value: cover)
                        .motion(.snappy, value: model.selection)
                } else {
                    ProgressView()
                        .controlSize(.large)
                }
                holdMenuLayer(area: area, lift: lift)
            }
            .frame(width: area.width, height: area.height)
            // The zoomed picture stays inside the canvas, off the status bar and the action row.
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
            .onAppear { updatePreviewResolution(area) }
            .onChange(of: cover) {
                // The dock folding away takes back the room a pan had under it.
                withAnimation(reduceMotion ? nil : .snappy) { pan = clampedPan(pan, area: area) }
            }
            .onChange(of: area) {
                updatePreviewResolution(area)
                // The keyboard coming up makes the canvas shorter.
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
        // The crop view is another picture, so the zoom starts over. Hide, Draw and Text keep it.
        .onChange(of: model.isCropping) {
            withAnimation(reduceMotion ? nil : .snappy) {
                zoom = 1
                pan = .zero
            }
        }
    }

    /// The layout of the picture on screen, from the document the shown preview was rendered from. The ring, the
    /// overlays and the bars are laid out from it, so they stay on the picture while a newer render is in flight.
    private var shownComposition: Composition {
        Layout.composition(for: model.previewDocument ?? model.document)
    }

    /// Whether the picture on screen has the edit's layout. Boxes, lines, arrows and notes map touches through the
    /// edit's crop and turn, so they wait out the render after a layout, crop or turn change.
    private var layoutIsShown: Bool {
        guard let shown = model.previewDocument else { return true }
        return Layout.composition(for: shown) == Layout.composition(for: model.document)
    }

    /// Where the screenshot the tools act on sits in the displayed render, and its tilt. Nil while cropping, when the
    /// render is that screenshot alone, and while a screenshot just added is not in the render yet.
    private func activePlacement(fitted: CGSize) -> (placement: Placement, scale: CGFloat)? {
        guard !model.isCropping else { return nil }
        let composition = shownComposition
        guard let placement = composition.placement(of: model.document.activeImageID) else { return nil }
        return (placement, fitted.width / CGFloat(max(composition.size.width, 1)))
    }

    /// The crop handles, the backdrop's move handle or the marks of the open tool, over the picture. A function of its
    /// own, so the picture's modifier chain stays short enough to type-check.
    @ViewBuilder
    private func toolOverlay(fitted: CGSize) -> some View {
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

    /// The menu a hold opened, over the picture and under the dock, with the rest of the canvas taking the tap that
    /// puts it away. It grows from the finger with a short spring; with Reduce Motion it fades.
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
        // The menu opening answers with a light tap.
        .sensoryFeedback(.impact(weight: .light), trigger: model.holdMenu?.id) { _, opened in opened != nil }
    }

    /// Where a canvas pixel is drawn in this view, through the fit, the zoom and the pan, before the dock's lift.
    private func screenPoint(ofCanvas point: CGPoint, fitted: CGSize, area: CGSize) -> CGPoint {
        let k = fitted.width / CGFloat(max(shownComposition.size.width, 1))
        return CGPoint(
            x: area.width / 2 + (point.x * k - fitted.width / 2) * zoom + pan.width,
            y: area.height / 2 + (point.y * k - fitted.height / 2) * zoom + pan.height)
    }

    /// With two or more screenshots on screen, a coral ring marks the one the tools act on.
    @ViewBuilder
    private func activeRing(fitted: CGSize) -> some View {
        if shownComposition.placements.count > 1, let active = activePlacement(fitted: fitted) {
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
    private func activateImage(at point: CGPoint, fitted: CGSize) {
        guard model.document.images.count > 1, !model.isCropping else { return }
        let composition = shownComposition
        let k = CGFloat(composition.size.width) / max(fitted.width, 1)
        let canvasPoint = CGPoint(x: point.x * k, y: point.y * k)
        guard let under = composition.placement(at: canvasPoint), under.imageID != model.document.activeImageID
        else { return }
        if let active = composition.placement(of: model.document.activeImageID) {
            let reach = Double(Self.markReach * k / zoom / CGFloat(max(active.scale, 0.0001)))
            if model.activeMarkTouches(canvasPoint: canvasPoint, reach: reach) { return }
        }
        model.activateImage(under.imageID)
    }

    /// How far, in screen points, a touch on a mark of the active screenshot still counts as on it.
    private static let markReach: CGFloat = 14

    /// Boxes, lines, arrows and text on the image. Hide draws and picks boxes, the Draw tool draws lines or arrows and
    /// erases, the Text tool adds and picks notes, and with no panel open a drag draws a box while a touch on a line,
    /// an arrow or a note picks or moves it. Each overlay covers the whole render, so lines, arrows and notes can be
    /// drawn and picked on the backdrop too; a box stays on the screenshot.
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
            // Lines are drawn under arrows, so a touch on an arrow reaches it first.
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
            // Text is drawn over arrows, so a touch on a note reaches it first.
            if model.panel == nil || model.panel == .text {
                NoteOverlay(
                    model: model, displaySize: fitted, imageFrame: frame, zoom: zoom,
                    hasSecondFinger: hasSecondFinger)
            }
        }
        // A tilted card's marks tilt with it, and touches on it map through the same tilt.
        .rotationEffect(
            .radians(rotation),
            anchor: UnitPoint(x: frame.midX / max(fitted.width, 1), y: frame.midY / max(fitted.height, 1)))
    }

    /// What VoiceOver reads for the picture: the size it will export at, how many areas are hidden, and how many
    /// arrows and notes it has.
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

    /// Zoom without a pinch, for VoiceOver.
    private func step(zoomBy factor: CGFloat, area: CGSize) {
        zoom = zoomRange(area: area).clamped(zoom * factor)
        pan = clampedPan(pan, area: area)
    }

    /// What VoiceOver reads for the zoom. Nothing at the fitted size.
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

    /// The zoom as a percent, during a pinch and for a moment after. A tap on it fits the picture again.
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

    /// Keeps the chip up for a moment after the pinch, then fades it out.
    private func hideZoomChipSoon() {
        zoomChipTask?.cancel()
        zoomChipTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            showsZoomChip = false
        }
    }

    /// Pan without a drag, for VoiceOver: a quarter of the view per step, and only while zoomed in.
    private func panStep(_ direction: CGSize, area: CGSize) {
        let moved = CGSize(
            width: pan.width + direction.width * area.width / 4,
            height: pan.height + direction.height * area.height / 4)
        pan = clampedPan(moved, area: area)
    }

    /// A box's frame in the canvas, through the backdrop layout, the zoom and the pan.
    private func boxFrame(_ rect: PixelRect, fitted: CGSize, area: CGSize) -> CGRect {
        let image = imageFrame(in: fitted)
        let crop = Layout.effectiveCrop(model.document.activeImage)
        let local = SelectionGeometry.displayRect(rect, displaySize: image.size, crop: crop)
            .offsetBy(dx: image.minX, dy: image.minY)
        let center = CGPoint(x: area.width / 2, y: area.height / 2)
        func place(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(
                x: center.x + (x - fitted.width / 2) * zoom + pan.width,
                y: center.y + (y - fitted.height / 2) * zoom + pan.height)
        }
        let a = place(local.minX, local.minY), b = place(local.maxX, local.maxY)
        return CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)
    }

    /// What is picked, as a frame in the canvas: the box, the line, the arrow or the note. Nil when nothing is.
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
        return nil
    }

    /// How far the picture moves up while the dock is over its lower part. What is picked stays in view: when it
    /// would sit under the dock the picture moves up just enough, and no further than the dock is tall. While
    /// cropping the picture is fitted above the dock instead, so it moves up by half the dock to sit in that room.
    private func dockLift(area: CGSize) -> CGFloat {
        guard cover > 0, let preview = model.preview else { return 0 }
        if model.isCropping { return -cover / 2 }
        guard let picked = pickedFrame(fitted: fittedSize(of: preview, in: area), area: area) else { return 0 }
        let room = max(area.height - cover, 2 * Self.margin + 1)
        return max(min(Self.shift(picked.minY, picked.maxY, within: room), 0), -cover)
    }

    /// The canvas sits above the keyboard, so the fitted picture already shows whole there. Zoomed in, the note whose
    /// words are typed might be off screen or under where the keyboard came up, so the picture pans until the note's
    /// box is inside the canvas, or centered when it is bigger. The pan from before the typing comes back when it ends.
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

    /// How far the span `low...high` moves to lie inside `0...length`, off the margin: nothing when it already does,
    /// and to the middle when it is bigger than the room.
    private static func shift(_ low: CGFloat, _ high: CGFloat, within length: CGFloat) -> CGFloat {
        if high - low > length - 2 * margin { return length / 2 - (low + high) / 2 }
        if low < margin { return margin - low }
        if high > length - margin { return length - margin - high }
        return 0
    }

    /// The whole pixels a rectangle in image pixels covers.
    private func pixelRect(_ bounds: CGRect) -> PixelRect {
        let x = Int(bounds.minX.rounded(.down))
        let y = Int(bounds.minY.rounded(.down))
        return PixelRect(
            x: x, y: y, width: max(Int(bounds.maxX.rounded(.up)) - x, 1),
            height: max(Int(bounds.maxY.rounded(.up)) - y, 1))
    }

    /// Where the active screenshot sits in the displayed render, before its tilt. The render carries the backdrop
    /// and the other screenshots except while cropping.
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

    /// The crop view is fitted above the dock, so its four corners are in reach. Everything else keeps its size
    /// whether the dock is up or not.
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
        // While the dock is over the lower part of the picture, two fingers can bring that part up into view.
        let up = model.isCropping ? 0 : cover
        guard zoom > 1 || up > 0 else { return .zero }
        return CGSize(
            width: min(max(proposed.width, -limitX), limitX),
            height: min(max(proposed.height, -limitY - up), limitY))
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
                // Past either end the pinch is held back, and it settles on the end when the fingers lift.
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
                        // Twice the size, with the tapped spot kept under the finger as far as the edges allow.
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
    /// The four VoiceOver actions "<verb> left", "right", "up" and "down". `step` gets a unit vector, y down.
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
        /// The pinch runs at the same time.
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
        /// The pinch and the two-finger pan start with the same two touches.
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

/// With Backdrop open, a drag on the screenshot slides it across the backdrop. With two or more screenshots a drag
/// that starts on one moves that one alone (`ShotImage.offset`), and a drag that starts on the backdrop slides them
/// all together. It lives in Backdrop because a drag on the picture means something else everywhere else: it draws a
/// box, a line or an arrow. One drag is one undo step.
struct BackdropMoveOverlay: View {
    let model: EditorModel
    let displaySize: CGSize

    /// What the drag moves, and where that was when the drag began.
    private enum Moving {
        case group(x: Double, y: Double)
        case image(UUID, from: ImageOffset)
    }

    @State private var moving: Moving?

    private static let space = "backdropMove"

    var body: some View {
        let layout = Layout.composition(for: model.document)
        let k = displaySize.width / CGFloat(max(layout.size.width, 1))
        let card = layout.group
        let isSeveral = layout.placements.count > 1
        // One screenshot is moved by a drag on it. Several are moved from anywhere on the canvas.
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
                .gesture(drag(layout: layout, k: k))
            if isSeveral { accessibleImages(layout: layout, k: k) }
        }
        .frame(width: displaySize.width, height: displaySize.height)
        .coordinateSpace(.named(Self.space))
        .sensoryFeedback(.selection, trigger: isCentered) { _, centered in centered && moving != nil }
        // A screenshot dragged back onto its own place snaps there, with a tick.
        .sensoryFeedback(.selection, trigger: inPlace) { before, now in now > before && moving != nil }
    }

    private func drag(layout: Composition, k: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
            .onChanged { value in
                guard let backdrop = model.document.backdrop else { return }
                let current = moving ?? begin(at: value.startLocation, layout: layout, k: k, backdrop: backdrop)
                if moving == nil {
                    moving = current
                    model.beginGesture()
                }
                switch current {
                case .group(let startX, let startY):
                    let freeX = Double(layout.size.width) - layout.group.width
                    let freeY = Double(layout.size.height) - layout.group.height
                    let x = Layout.movedOffset(from: startX, by: value.translation.width / k, free: freeX)
                    let y = Layout.movedOffset(from: startY, by: value.translation.height / k, free: freeY)
                    model.apply {
                        $0.backdrop?.offsetX = x
                        $0.backdrop?.offsetY = y
                    }
                case .image(let id, let from):
                    let offset = ImageOffset(
                        x: from.x + Double(value.translation.width / k) / Double(max(layout.size.width, 1)),
                        y: from.y + Double(value.translation.height / k) / Double(max(layout.size.height, 1)))
                    model.setImageOffset(offset, of: id)
                }
            }
            .onEnded { _ in
                moving = nil
                model.endGesture()
            }
    }

    /// A drag that starts on one screenshot of several moves it. Any other drag slides the group.
    private func begin(at point: CGPoint, layout: Composition, k: CGFloat, backdrop: Backdrop) -> Moving {
        let canvasPoint = CGPoint(x: point.x / k, y: point.y / k)
        if layout.placements.count > 1, let under = layout.placement(at: canvasPoint),
            let image = model.document.images.first(where: { $0.id == under.imageID })
        {
            return .image(image.id, from: image.offset)
        }
        return .group(x: backdrop.offsetX, y: backdrop.offsetY)
    }

    /// One element a screenshot, so VoiceOver can move each by itself without a drag.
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

    /// Moves one screenshot a twentieth of the canvas, for VoiceOver. One call is one undo step.
    private func nudge(_ image: ShotImage, dx: Double, dy: Double) {
        model.beginGesture()
        model.setImageOffset(ImageOffset(x: image.offset.x + dx / 20, y: image.offset.y + dy / 20), of: image.id)
        model.endGesture()
    }

    /// Slides the screenshot a tenth of the free space on the backdrop, for VoiceOver. One call is one undo step.
    private func slide(dx: Double, dy: Double) {
        let layout = Layout.composition(for: model.document)
        let card = layout.group
        guard let backdrop = model.document.backdrop else { return }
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

/// Dims outside the crop, draws a rule-of-thirds grid, and lets the four corners and the inside be dragged.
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

    /// Moves or resizes the crop by a twentieth of the picture's long side, for VoiceOver. One call is one undo step.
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
