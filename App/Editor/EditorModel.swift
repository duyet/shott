import CoreGraphics
import Foundation
import Observation
import os

enum EditorTool: String, CaseIterable, Identifiable {
    case backdrop, draw, arrow, text, redact, crop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .backdrop: "Backdrop"
        case .crop: "Crop"
        case .redact: "Hide"
        case .draw: "Draw"
        case .arrow: "Arrow"
        case .text: "Text"
        }
    }

    var howTo: String {
        switch self {
        case .backdrop: "Pick a color, photo, or wallpaper, then drag the shot to place it."
        case .crop: "Drag the corners to trim. Rotate turns the picture."
        case .redact: "Tap a word or drag a box over anything you want to hide. Hold the picture for a menu."
        case .draw: "Draw with a pen or a marker. The eraser takes away a line or an arrow it touches."
        case .arrow: "Drag to draw an arrow. Drag its ends to aim it and its middle to bend it."
        case .text: "Tap the image to add words. Drag them to move, and drag the corner to size and turn them."
        }
    }

    var symbol: String {
        switch self {
        case .backdrop: "rectangle.center.inset.filled"
        case .crop: "crop"
        case .redact: "eye.slash"
        case .draw: "scribble.variable"
        case .arrow: "arrow.up.right"
        case .text: "textformat"
        }
    }

}

/// What a new box hides: the words in it, or all of it. A text box keeps its OCR word boxes in `RedactTarget`.
enum RedactScope: String, CaseIterable, Identifiable {
    case text, area

    var id: String { rawValue }

    init(_ target: RedactTarget) {
        switch target {
        case .area: self = .area
        case .text: self = .text
        }
    }

    var title: String {
        switch self {
        case .text: "Text"
        case .area: "Area"
        }
    }

    var symbol: String {
        switch self {
        case .text: "textformat"
        case .area: "rectangle.dashed"
        }
    }

    var hint: String {
        switch self {
        case .text: "Text hides only the words Shott finds in the box."
        case .area: "Area hides the whole box."
        }
    }
}

/// What a drag does in the Draw tool: Pen and Marker draw lines, and Eraser takes away every line and arrow it
/// touches. Arrows have their own tool.
enum DrawMode: String, CaseIterable, Identifiable {
    case pen, marker, eraser

    var id: String { rawValue }

    init(_ kind: StrokeKind) {
        switch kind {
        case .pen: self = .pen
        case .marker: self = .marker
        }
    }

    var title: String {
        switch self {
        case .pen: "Pen"
        case .marker: "Marker"
        case .eraser: "Eraser"
        }
    }

    /// The kind of line this mode draws. Nil for Eraser.
    var strokeKind: StrokeKind? {
        switch self {
        case .pen: .pen
        case .marker: .marker
        case .eraser: nil
        }
    }

    /// With a backdrop the hint says that lines can go on it too.
    func hint(hasBackdrop: Bool) -> String {
        switch self {
        case .pen, .marker:
            hasBackdrop
                ? "Draw anywhere, on the screenshot or the backdrop. Two fingers move and zoom. Tap a line to change it."
                : "Draw with one finger. Two fingers move and zoom. Tap a line to change it."
        case .eraser: "Drag across a line or an arrow to take it away."
        }
    }
}

extension RedactStyle: Identifiable {
    var id: String { rawValue }

    var title: String {
        switch self {
        case .blur: "Blur"
        case .pixelate: "Pixelate"
        case .solid: "Redact"
        case .erase: "Erase"
        }
    }

    var hint: String {
        switch self {
        case .blur: "Blur smudges it into soft color."
        case .pixelate: "Pixelate turns it into blocks."
        case .solid: "Redact covers it with a solid bar."
        case .erase: "Erase fills it from its edges, so nothing of it is exported. Best for passwords and codes."
        }
    }
}

/// A one-line message for the editor to show. The id makes two equal messages in a row distinct.
struct EditorNotice: Equatable {
    let id = UUID()
    let message: String
}

enum ExportError: Error, Equatable {
    /// A redaction could not be burned in. Nothing is exported, so hidden pixels never leave the app.
    case redactionFailed
    /// The picture could not be made for any other reason, such as a failed PNG encode.
    case imageFailed

    /// The cause of a render or encode failure. Only a `RedactorError` blames the redaction.
    init(_ error: Error) {
        self = error is RedactorError ? .redactionFailed : .imageFailed
    }

    /// The one line to show the user.
    var message: String {
        switch self {
        case .redactionFailed: "Couldn't hide the redacted areas, so nothing was exported."
        case .imageFailed: "Couldn't make the image. Try again."
        }
    }
}

@Observable @MainActor
final class EditorModel {
    private(set) var history: History {
        didSet {
            scheduleRender()
            if history.current != oldValue.current, !isAutomatic { taps += 1 }
            if history.current.backdrop != oldValue.current.backdrop, !isAutomatic { rememberBackdrop() }
            if SharedContainer.isExtension, history.current != oldValue.current { scheduleAutosave() }
        }
    }
    /// Edits in flight during a drag. They render live and become one undo step when the drag ends.
    private var draft: ShotDocument? {
        didSet {
            scheduleRender()
            if lift != nil { scheduleLayerRender() }
        }
    }
    var panel: EditorTool? {
        didSet {
            guard panel != oldValue else { return }
            endGesture()
            // A box stays picked while Hide is open and when it closes, so its bar is there again.
            // Another tool clears the pick.
            if let tool = selection?.tool, panel != tool, !(oldValue == tool && panel == nil) { selection = nil }
            recognized = nil
            holdMenu = nil
            scheduleRender()
        }
    }
    var cropAspect: CropAspect = .free
    /// The dock (the tray and the six tools) was asked for with a tap on bare picture. At rest it is folded away and
    /// the picture has the room. An open tool or a picked mark shows it too (`dockIsShown`).
    var showsDock = false
    /// Counts the words a tap hid, so the editor can answer each with a light tap of its own.
    private(set) var wordsHiddenByTap = 0
    /// The box the last tap on a word made, so the canvas can fade the word into it.
    private(set) var wordFade: WordFade?
    /// The menu a hold on the picture opened, at the finger. Nil while there is none.
    private(set) var holdMenu: HoldMenu?
    private(set) var preview: CGImage?
    /// The document `preview` was rendered from (while cropping, the active screenshot alone and whole). The canvas
    /// lays the ring, the boxes and the handles out from it, so they stay on the picture on screen while a newer
    /// render is in flight.
    private(set) var previewDocument: ShotDocument?
    var previewMaxPixel: Int? { didSet { if previewMaxPixel != oldValue { scheduleRender() } } }
    /// The preview's long side while a drag or a slider edits a draft, at most. Zoomed in, `previewMaxPixel` is nil so
    /// real pixels show, and rendering the whole picture at full size on every touch move hitches on a long capture.
    /// The full size comes back when the drag ends.
    var previewGestureMaxPixel: Int? {
        didSet { if previewGestureMaxPixel != oldValue, draft != nil { scheduleRender() } }
    }
    /// A mark a drag, or the typing in a note, holds off the preview (docs/design/canvas-marks.md, "Lifted marks").
    /// While it is held the preview renders without it, once, and the canvas draws it where the drag has it: a line,
    /// an arrow or a note from its own small layer (`liftLayer`), a box as a live stand-in. So the mark moves with its
    /// outline at the touch rate, and no move or letter renders the whole picture. When the drag or the typing ends it
    /// lands: the preview renders once with it, and the lift is let go in the turn that preview shows, so nothing
    /// flickers or jumps. Exports never see a lift.
    struct Lift: Equatable {
        /// Tells this lift from the next one, so a late render never shows or lets go of the wrong one.
        let token: Int
        let mark: Selection
        let imageID: UUID
        var isHeld = true
        /// A text box finds its words again after a move. It lands when they are found, so the moved box never shows
        /// the words it covers in between.
        var landsAfterPlacement = false
    }

    private(set) var lift: Lift?
    /// The lifted line, arrow or note alone, at the preview's scale. Nil for a box, and until the first one is drawn.
    private(set) var liftLayer: MarkLayer?
    /// The lift whose mark the preview on screen was rendered without.
    private(set) var previewLiftToken: Int?
    /// The lift the canvas draws: only while the preview on screen lacks its mark. At the start of a drag it waits for
    /// the first render without the mark, so the mark never shows twice.
    var shownLift: Lift? {
        guard let lift, lift.token == previewLiftToken else { return nil }
        return lift
    }
    /// The Recent entry this edit is kept in, once it has been saved or when it was reopened from Home.
    private(set) var recentID: UUID?
    /// How new boxes hide, and what they cover. New boxes blur the words in them, so the rest of the screenshot stays
    /// as it was. The last choice is remembered.
    private(set) var redactStyle: RedactStyle
    private(set) var redactScope: RedactScope
    /// The wash color. Gray until the user picks another, then remembered.
    private(set) var redactTint: RedactTint
    /// How far a new blur spreads, 0...1. Remembered with the other redact choices.
    private(set) var redactStrength: Double
    /// What is picked on the image. One thing at a time, so one bar shows: picking a box lets go of an arrow, and
    /// picking an arrow lets go of a box.
    enum Selection: Equatable {
        case redaction(UUID)
        case arrow(UUID)
        case text(UUID)
        case stroke(UUID)

        /// The tool whose panel keeps this pick while it is open, and when it closes.
        var tool: EditorTool {
            switch self {
            case .redaction: .redact
            case .arrow: .arrow
            case .stroke: .draw
            case .text: .text
            }
        }
    }

    /// Picking anything else ends the typing in a note, as Done does.
    private(set) var selection: Selection? {
        didSet {
            if let editing = editingTextID, selection != .text(editing) { endGesture() }
        }
    }

    var selectedRedactionID: UUID? {
        guard case .redaction(let id)? = selection else { return nil }
        return id
    }

    var selectedArrowID: UUID? {
        guard case .arrow(let id)? = selection else { return nil }
        return id
    }

    var selectedTextID: UUID? {
        guard case .text(let id)? = selection else { return nil }
        return id
    }

    var selectedStrokeID: UUID? {
        guard case .stroke(let id)? = selection else { return nil }
        return id
    }

    /// How new notes look. The last choices are remembered.
    private(set) var textStyle: TextStyle
    private(set) var textFont: TextFont
    private(set) var textAlign: TextAlign
    private(set) var textTint: RedactTint
    private(set) var textSize: Double
    /// The note whose words are being typed. The typing is one undo step, and a note left empty when it ends is
    /// removed.
    private(set) var editingTextID: UUID?
    var isEditingText: Bool { editingTextID != nil }
    /// How new arrows look. The last choices are remembered.
    private(set) var arrowStyle: ArrowStyle
    private(set) var arrowTint: RedactTint
    private(set) var arrowWidth: Double
    /// Nil is the automatic edge.
    private(set) var arrowEdge: RedactTint?
    /// What a drag does in the Draw tool, and how new lines of each kind look. The last choices are remembered.
    private(set) var drawMode: DrawMode
    private(set) var strokeTints: [StrokeKind: RedactTint]
    private(set) var strokeWidths: [StrokeKind: Double]
    /// The area Vision is reading right now. The canvas shows a spinner there.
    private(set) var pendingSelection: PixelRect?
    private(set) var recognized: RecognizedCopy?
    /// How long the "Copied" bar stays after a hold on the image.
    @ObservationIgnored var recognizedLifetime: Duration = .seconds(6)
    @ObservationIgnored private var recognizedExpiry: Task<Void, Never>?
    private(set) var notice: EditorNotice?
    /// Vision is looking for private details in the whole picture.
    private(set) var isScanning = false
    /// A box is being placed: Vision is reading the words it covers.
    var isPlacing: Bool { placements > 0 }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let recents: RecentStore
    @ObservationIgnored private let analytics: Analytics
    /// Steps since the editor opened or the last export: tool opens, edits, undo and redo, and the wand. What Shott
    /// does by itself on the user's behalf is not counted. The loop is meant to take five or fewer.
    @ObservationIgnored private var taps = 0
    @ObservationIgnored private var isAutomatic = false
    /// Every word the look at a screenshot found, in the frame it had then, for a tap on a word. In memory only.
    private var foundWords: [UUID: (boxes: [PixelRect], size: PixelSize, quarters: Int)] = [:]
    /// What the last tap on bare picture did, and when. A double tap zooms and a two-finger tap undoes, and each
    /// starts as a tap: they take back what that tap did.
    @ObservationIgnored private var lastTap: (effect: TapEffect, at: ContinuousClock.Instant)?
    /// A two-finger tap just undid a step. Its first finger lifting is no tap.
    @ObservationIgnored private var ignoresTapsUntil: ContinuousClock.Instant?
    @ObservationIgnored private var renderTask: Task<Void, Never>?
    @ObservationIgnored private var layerTask: Task<Void, Never>?
    @ObservationIgnored private var liftCount = 0
    /// How many whole previews and lifted-mark layers were rendered. Tests hold a drag to a budget with them.
    @ObservationIgnored private(set) var previewRenders = 0
    @ObservationIgnored private(set) var layerRenders = 0
    @ObservationIgnored private var lastRender: (document: ShotDocument, maxPixel: Int?)?
    /// Preview and export share the burned-in shot, so a backdrop drag or a Copy does not redact the pixels again.
    @ObservationIgnored private let renderCache = RenderCache()
    @ObservationIgnored private var pendingCommit: Task<Void, Never>?
    /// The look for private details in flight. Export waits for it, so a quick Copy never leaks what it would hide.
    @ObservationIgnored private var scans: [(token: UUID, imageID: UUID, task: Task<Int, Never>)] = []
    /// The last look queued. Each one waits for the one before it: one Vision pass at a time.
    @ObservationIgnored private var scanTail: Task<Int, Never>?
    /// How many looks are running or queued. Export and Recent wait until it is zero.
    private var scansPending = 0
    /// Box work that waits for Vision: a new box, a scope switch, the end of a move. Export and Recent wait for it, so
    /// a quick Copy never leaves out a box the user just drew.
    @ObservationIgnored private var placement: Task<Void, Never>?
    /// How many boxes are being placed. Share is unavailable until it is zero.
    private var placements = 0
    /// Counts Undo and Redo. A placement that started before one of them drops its result.
    @ObservationIgnored private var placementEpoch = 0
    /// For the usage events: when this edit opened, how often it was exported, and what was already reported.
    @ObservationIgnored private let openedAt = ContinuousClock.now
    @ObservationIgnored private var exportCount = 0
    @ObservationIgnored private var didTrackClose = false
    @ObservationIgnored private var didTrackPreviewFailure = false
    /// The document as Recent last got it, so keeping an unchanged edit again writes nothing.
    @ObservationIgnored private var keptDocument: ShotDocument?
    /// The save to Recent in flight. The next one waits for it.
    @ObservationIgnored private var saving: Task<Bool, Never>?
    /// The share extension's pending save: it keeps the edit in Recent a moment after each undo step.
    @ObservationIgnored private var autosave: Task<Void, Never>?

    private init(
        history: History, recentID: UUID?, defaults: UserDefaults, previewMaxPixel: Int?, recents: RecentStore,
        analytics: Analytics
    ) {
        self.defaults = defaults
        self.recents = recents
        self.analytics = analytics
        self.redactStyle = defaults.string(forKey: SettingKey.redactStyle).flatMap(RedactStyle.init(rawValue:)) ?? .blur
        self.redactScope = defaults.string(forKey: SettingKey.redactScope).flatMap(RedactScope.init(rawValue:)) ?? .text
        self.redactTint = defaults.string(forKey: SettingKey.redactTint).flatMap(RedactTint.init(storage:)) ?? .gray
        self.redactStrength = Self.storedStrength(in: defaults)
        self.arrowStyle = defaults.string(forKey: SettingKey.arrowStyle).flatMap(ArrowStyle.init(rawValue:)) ?? .bold
        self.arrowTint = defaults.string(forKey: SettingKey.arrowTint).flatMap(RedactTint.init(storage:)) ?? .coral
        self.arrowWidth = Self.unitRange(
            defaults.object(forKey: SettingKey.arrowWidth) as? Double ?? Arrow.defaultWidth)
        self.arrowEdge = defaults.string(forKey: SettingKey.arrowEdge).flatMap(RedactTint.init(storage:))
        self.drawMode = defaults.string(forKey: SettingKey.drawMode).flatMap(DrawMode.init(rawValue:)) ?? .pen
        var tints: [StrokeKind: RedactTint] = [:]
        var widths: [StrokeKind: Double] = [:]
        for kind in StrokeKind.allCases {
            tints[kind] =
                defaults.string(forKey: SettingKey.strokeTint(kind)).flatMap(RedactTint.init(storage:))
                ?? RedactTint.strokePresets(kind)[0]
            widths[kind] = Self.unitRange(
                defaults.object(forKey: SettingKey.strokeWidth(kind)) as? Double ?? Stroke.defaultWidth)
        }
        self.strokeTints = tints
        self.strokeWidths = widths
        self.textStyle = defaults.string(forKey: SettingKey.textStyle).flatMap(TextStyle.init(rawValue:)) ?? .label
        self.textFont = defaults.string(forKey: SettingKey.textFont).flatMap(TextFont.init(rawValue:)) ?? .rounded
        self.textAlign = defaults.string(forKey: SettingKey.textAlign).flatMap(TextAlign.init(rawValue:)) ?? .center
        self.textTint = defaults.string(forKey: SettingKey.textTint).flatMap(RedactTint.init(storage:)) ?? .coral
        self.textSize = Self.unitRange(defaults.object(forKey: SettingKey.textSize) as? Double ?? TextNote.defaultSize)
        self.recentID = recentID
        self.history = history
        self.previewMaxPixel = previewMaxPixel
        scheduleRender()
    }

    convenience init(
        source: SourceImage, defaults: UserDefaults = SharedContainer.defaults, previewMaxPixel: Int? = 1600,
        recents: RecentStore = .shared, analytics: Analytics = .shared
    ) {
        self.init(
            sources: [source], defaults: defaults, previewMaxPixel: previewMaxPixel, recents: recents,
            analytics: analytics)
    }

    /// A new edit of one or more screenshots, in order, on the remembered backdrop.
    convenience init(
        sources: [SourceImage], defaults: UserDefaults = SharedContainer.defaults, previewMaxPixel: Int? = 1600,
        recents: RecentStore = .shared, analytics: Analytics = .shared
    ) {
        let images = sources.prefix(ShotDocument.maxImages).map { ShotImage(source: $0) }
        self.init(
            history: History(ShotDocument(images: images, backdrop: Self.newShotBackdrop(in: defaults))),
            recentID: nil, defaults: defaults, previewMaxPixel: previewMaxPixel, recents: recents, analytics: analytics)
    }

    /// Reopens a Recent edit exactly as it was left. The remembered backdrop is not applied to it.
    convenience init(
        document: ShotDocument, recentID: UUID, defaults: UserDefaults = SharedContainer.defaults,
        previewMaxPixel: Int? = 1600, recents: RecentStore = .shared, analytics: Analytics = .shared
    ) {
        self.init(
            history: History(document), recentID: recentID, defaults: defaults, previewMaxPixel: previewMaxPixel,
            recents: recents, analytics: analytics)
    }

    var document: ShotDocument { draft ?? history.current }
    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }
    var outputSize: PixelSize {
        Renderer.outputSize(
            canvas: Layout.composition(for: document).size, budget: Renderer.outputBudget(for: document))
    }
    var isCropping: Bool { panel == .crop }
    /// The Hide, Draw, Arrow and Text tools take touches on the image.
    var isSelecting: Bool { panel == .redact || panel == .draw || panel == .arrow || panel == .text }
    /// A drag on the image draws a box. With no panel open it hides an area, as the Redact tool does.
    var drawsOnImage: Bool { panel == nil || isSelecting }
    /// A box or an arrow is being moved or reshaped. Its bar hides until the drag ends. The bar's own slider also
    /// edits in a draft, so an open draft is not enough to tell: a slider that hid its bar could not be dragged.
    private(set) var isReshaping = false
    /// The arrow a drag is drawing, so its end counts it as added once, and a move or a bend never does.
    private var drawingArrowID: UUID?
    var isCropped: Bool { document.activeImage.crop != PixelRect(document.activeImage.orientedSize) }

    /// Whether the edit already has this tool's work, which the bar marks.
    func isInUse(_ tool: EditorTool) -> Bool {
        switch tool {
        case .backdrop: document.backdrop != nil
        case .crop: isCropped || Orientation.normalized(document.activeImage.quarters) != 0
        case .redact: !document.activeImage.redactions.isEmpty
        case .draw: !document.activeImage.strokes.isEmpty
        case .arrow: !document.activeImage.arrows.isEmpty
        case .text: !document.activeImage.texts.isEmpty
        }
    }

    func apply(_ change: (inout ShotDocument) -> Void) {
        if draft != nil {
            change(&draft!)
        } else {
            history.apply(change)
        }
    }

    func beginGesture() {
        cancelPendingCommit()
        if draft == nil { draft = history.current }
    }

    func endGesture() {
        cancelPendingCommit()
        if isReshaping { isReshaping = false }
        landLift()
        if let editing = editingTextID {
            editingTextID = nil
            if document.activeImage.texts.first(where: { $0.id == editing })?.isBlank == true {
                apply { $0.activeImage.texts.removeAll { $0.id == editing } }
                if selection == .text(editing) { selection = nil }
            }
        }
        guard let finished = draft else { return }
        draft = nil
        history.apply { $0 = finished }
    }

    /// For controls with no end-of-drag signal, such as ColorPicker: changes within a short pause share one undo step.
    func applyCoalesced(_ change: (inout ShotDocument) -> Void) {
        beginGesture()
        apply(change)
        pendingCommit = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.endGesture()
        }
    }

    /// Whether another screenshot can join this edit. The share extension edits one screenshot.
    var canAddImages: Bool { !SharedContainer.isExtension && document.canAddImage }

    /// How many more screenshots fit in the edit.
    var imageRoom: Int { ShotDocument.maxImages - document.images.count }

    /// Adds screenshots after the others, in order, as one undo step, and makes the last one active. Each has its
    /// private details hidden as its own undo step, as a new screenshot has on open.
    func addImages(_ sources: [SourceImage]) async {
        let added = sources.prefix(imageRoom).map { ShotImage(source: $0) }
        guard !added.isEmpty else { return }
        endGesture()
        selection = nil
        apply { doc in
            for image in added { doc.insert(image) }
        }
        guard Self.shouldAutoHide(in: defaults) else { return }
        await hidePrivateDetails(inEach: added.map(\.id))
    }

    /// Puts another picture in the place of a screenshot. Its boxes, marks and crop belonged to the old picture, so
    /// the new one starts bare.
    func replaceImage(_ id: UUID, with source: SourceImage) async {
        var image = ShotImage(source: source)
        // The new picture takes the place the old one was moved to.
        image.offset = document.images.first { $0.id == id }?.offset ?? .zero
        endGesture()
        selection = nil
        apply { $0.replace(id, with: image) }
        if Self.shouldAutoHide(in: defaults) { await hidePrivateDetails(in: image.id) }
    }

    /// A copy of a screenshot with everything on it, right after it.
    func duplicateImage(_ id: UUID) {
        guard document.canAddImage, let index = document.images.firstIndex(where: { $0.id == id }) else { return }
        endGesture()
        selection = nil
        let copy = document.images[index].duplicated()
        apply { $0.insert(copy, at: index + 1) }
    }

    func removeImage(_ id: UUID) {
        guard document.images.count > 1 else { return }
        endGesture()
        selection = nil
        apply { $0.remove(id) }
    }

    /// Moves a screenshot to `index` in the order, which is the order they are laid out and drawn in.
    func moveImage(_ id: UUID, to index: Int) {
        endGesture()
        apply { $0.move(id, to: index) }
    }

    /// The first-run line about the gestures on the picture.
    static let gestureHint = "Tap a word to hide it, or drag over an area"

    /// Makes another screenshot the one the tools act on. What was picked belongs to the screenshot before, so it is
    /// let go.
    func activateImage(_ id: UUID) {
        guard id != document.activeImageID, document.images.contains(where: { $0.id == id }) else { return }
        endGesture()
        selection = nil
        recognized = nil
        holdMenu = nil
        history.activate(id)
        dropStaleCropAspect()
    }

    func undo() {
        endGesture()
        holdMenu = nil
        placementEpoch += 1
        history.undo()
        dropStaleCropAspect()
    }

    func redo() {
        endGesture()
        holdMenu = nil
        placementEpoch += 1
        history.redo()
        dropStaleCropAspect()
    }

    /// Undo and redo can give the crop another shape. The picked aspect then no longer describes it, and would keep
    /// its chip lit and the next drag locked to it.
    private func dropStaleCropAspect() {
        guard let ratio = cropAspect.ratio(for: document.activeImage.orientedSize) else { return }
        let crop = document.activeImage.crop
        if abs(CGFloat(crop.width) / CGFloat(max(crop.height, 1)) - ratio) > 0.02 { cropAspect = .free }
    }

    func open(_ tool: EditorTool) {
        taps += 1
        if tool == .backdrop, document.backdrop == nil {
            isAutomatic = true
            apply { $0.backdrop = Self.lastBackdrop(in: defaults) ?? Backdrop() }
            isAutomatic = false
        }
        if tool == .crop { cropStart = document }
        panel = tool
        // Text opens with a note already on the picture, to move, style and edit. A note that is picked stays the
        // one the panel works on.
        // Shott's own step, not one of the user's taps.
        if tool == .text, selectedTextID == nil {
            isAutomatic = true
            addTextInView()
            isAutomatic = false
        }
        // The words are typed at once: the note is ready with the keyboard up, and typing replaces the placeholder.
        if tool == .text, let id = selectedTextID { editText(id) }
        analytics.track(.toolOpened(tool))
    }

    /// A tap on a tool in the bar: it opens the tool, or closes it when it is the open one.
    func toggle(_ tool: EditorTool) {
        if panel == tool {
            panel = nil
        } else {
            open(tool)
        }
    }

    // MARK: Dock

    /// The tool whose options the dock's tray shows: the open tool, or the tool of what is picked on the image. Nil
    /// is the tray at rest.
    var trayTool: EditorTool? { panel ?? selection?.tool }

    /// The tray and the tools show when they were asked for, while a tool is open and while something is picked.
    var dockIsShown: Bool { showsDock || trayTool != nil }

    /// A tap on a tool in the dock. Nothing has a Done: a tap on the tool the tray shows puts it away and lets go of
    /// what is picked, so the tray is at rest again. A tap on another tool opens that one.
    func toggleInDock(_ tool: EditorTool) {
        showsDock = true
        guard trayTool == tool else { return open(tool) }
        endGesture()
        panel = nil
        selection = nil
    }

    /// Puts the open tool away and lets go of what is picked. The dock stays as it was asked for.
    func closeTray() {
        endGesture()
        panel = nil
        selection = nil
    }

    /// The action row's Tools button while the dock is up: the open tool is put away, what is picked is let go of,
    /// and the dock folds, so the picture has the room again.
    func foldDock() {
        closeTray()
        holdMenu = nil
        lastTap = nil
        showsDock = false
    }

    // MARK: Crop is a mode

    /// The edit as it was when Crop opened, for Cancel.
    @ObservationIgnored private var cropStart: ShotDocument?

    /// Cancel in Crop: the crop and the turn go back to what they were when Crop opened, as one undo step, and Crop
    /// closes.
    func cancelCrop() {
        endGesture()
        if let start = cropStart, start != document { apply { $0 = start } }
        cropStart = nil
        dropStaleCropAspect()
        panel = nil
        selection = nil
    }

    // MARK: A tap on the backdrop

    /// Whether `point`, in the active screenshot's pixels, lies on the backdrop: the edit has one, and no screenshot's
    /// card covers the point.
    func isOnBackdrop(_ point: CGPoint) -> Bool {
        guard document.backdrop != nil else { return false }
        let composition = Layout.composition(for: document)
        guard let active = composition.placement(of: document.activeImageID) else { return false }
        return composition.placement(at: active.canvasPoint(of: point)) == nil
    }

    // MARK: Taps on the picture

    /// What a tap on bare picture did, so a double tap or a two-finger tap can take it back.
    private enum TapEffect: Equatable {
        case dock
        case word(UUID)
        /// Backdrop opened, and whether the dock was up before.
        case backdrop(wasShown: Bool)
    }

    /// How long after a tap a double tap or a two-finger tap still takes it back.
    private static let tapWindow: Duration = .milliseconds(450)

    /// A tap on the active screenshot at `point`, in its pixels, with no tool open or in Hide. On a box it picks the
    /// box. On a word the look found it hides the word at once. With something picked it lets go of it. With no tool
    /// open, a tap on the backdrop opens Backdrop, and one on bare picture shows the dock, or folds it away.
    func tapPicture(at point: CGPoint) {
        if let until = ignoresTapsUntil, ContinuousClock.now < until { return }
        if let box = document.activeImage.redactions.last(where: { $0.rect.cgRect.contains(point) }) {
            // The second tap of a double tap lands on the box its first tap made, and the double tap still takes
            // that box back.
            if lastTap?.effect != .word(box.id) { lastTap = nil }
            selection = .redaction(box.id)
            return
        }
        if let word = word(at: point) {
            let id = hide(word)
            lastTap = (.word(id), .now)
            return
        }
        lastTap = nil
        if selection != nil {
            selection = nil
            return
        }
        guard panel == nil else { return }
        if isOnBackdrop(point) {
            lastTap = (.backdrop(wasShown: showsDock), .now)
            showsDock = true
            open(.backdrop)
            return
        }
        toggleDockByTap()
    }

    /// A tap on the page around the picture, with no tool open: it lets go of what is picked, or shows the dock, or
    /// folds it away.
    func tapMargin() {
        if let until = ignoresTapsUntil, ContinuousClock.now < until { return }
        guard panel == nil, !isEditingText else { return }
        if selection != nil {
            selection = nil
            return
        }
        toggleDockByTap()
    }

    /// The two taps of a double tap each toggle the dock, so a double tap, which zooms, leaves it as it was.
    private func toggleDockByTap() {
        showsDock.toggle()
        lastTap = (.dock, .now)
    }

    /// A double tap zooms, and its first tap may have hidden a word or opened Backdrop. The word shows again, and
    /// Backdrop closes with the dock as it was.
    func takeBackWordTap() {
        guard let tap = lastTap else { return }
        switch tap.effect {
        case .dock:
            return
        case .backdrop(let wasShown):
            lastTap = nil
            guard ContinuousClock.now - tap.at < Self.tapWindow, panel == .backdrop else { return }
            panel = nil
            showsDock = wasShown
        case .word(let id):
            lastTap = nil
            guard ContinuousClock.now - tap.at < Self.tapWindow else { return }
            guard document.activeImage.redactions.last?.id == id, canUndo else { return }
            selection = nil
            undo()
        }
    }

    /// A two-finger tap on the picture undoes one step. Its first finger may have made a tap of its own, which is
    /// taken back first, and the tap its last finger makes on lifting is ignored.
    func undoByTwoFingerTap() {
        if let tap = lastTap, ContinuousClock.now - tap.at < Self.tapWindow {
            if tap.effect == .dock { showsDock.toggle() } else { takeBackWordTap() }
        }
        lastTap = nil
        ignoresTapsUntil = .now + Self.tapWindow
        guard canUndo else { return }
        undo()
    }

    /// The words the look found in a screenshot, in the frame it has now, without the ones a box already hides.
    /// Empty until a look has read the screenshot.
    func tappableWords(in imageID: UUID? = nil) -> [PixelRect] {
        let id = imageID ?? document.activeImageID
        guard let found = foundWords[id], let image = document.images.first(where: { $0.id == id }) else { return [] }
        let crop = Layout.effectiveCrop(image).cgRect
        return Orientation.rotateCW(found.boxes, in: found.size, quarters: image.quarters - found.quarters)
            .filter { word in
                crop.intersects(word.cgRect) && !image.redactions.contains { $0.hides(word) }
            }
    }

    /// Whether a tap on a word of the active screenshot would hide it, for the line of help in the tray.
    var hasTappableWords: Bool { !tappableWords().isEmpty }

    /// The word of the active screenshot under `point`, in its pixels: the smallest one, when two overlap.
    private func word(at point: CGPoint) -> PixelRect? {
        guard panel == nil || panel == .redact else { return nil }
        guard Layout.effectiveCrop(document.activeImage).cgRect.contains(point) else { return nil }
        return tappableWords()
            .filter { $0.cgRect.insetBy(dx: -4, dy: -4).contains(point) }
            .min { $0.width * $0.height < $1.width * $1.height }
    }

    /// Hides one word as a text box with the current style, as one undo step, and picks it, so the tray shows its
    /// options. Returns the box's id.
    @discardableResult
    func hide(_ word: PixelRect) -> UUID {
        endGesture()
        let imageID = document.activeImageID
        let size = document.activeImage.orientedSize
        let redaction = Redaction(
            rect: Redactor.outline(of: [word], in: size) ?? word, style: redactStyle, target: .text(boxes: [word]),
            tint: redactTint, strength: redactStrength)
        apply { $0.updateImage(imageID) { $0.redactions.append(redaction) } }
        selection = .redaction(redaction.id)
        wordFade = WordFade(id: redaction.id, rect: redaction.rect)
        wordsHiddenByTap += 1
        analytics.track(.redactionAdded(style: redaction.style, scope: .text))
        return redaction.id
    }

    // MARK: The hold menu

    /// What the last tap on a word hid: the box's id and its outline, in the active screenshot's pixels.
    struct WordFade: Equatable {
        let id: UUID
        let rect: PixelRect
    }

    /// The small menu a hold on the picture opens at the finger (docs/design/one-thumb.md, section 4). What is
    /// picked from it lands where the finger held.
    struct HoldMenu: Equatable, Identifiable {
        enum Item: String, Identifiable {
            case arrow, text, pen, hideArea, crop, copyWords

            var id: String { rawValue }

            var title: String {
                switch self {
                case .arrow: "Arrow"
                case .text: "Text"
                case .pen: "Pen"
                case .hideArea: "Hide area"
                case .crop: "Crop"
                case .copyWords: "Copy words"
                }
            }

            var symbol: String {
                switch self {
                case .arrow: EditorTool.arrow.symbol
                case .text: EditorTool.text.symbol
                case .pen: "pencil.tip"
                case .hideArea: EditorTool.redact.symbol
                case .crop: EditorTool.crop.symbol
                case .copyWords: "doc.on.doc"
                }
            }
        }

        let id = UUID()
        /// Where the finger held, in canvas pixels. The menu is drawn there.
        let canvasPoint: CGPoint
        /// The same spot in the turned frame of the screenshot that was active when the menu opened.
        let point: CGPoint
        let items: [Item]
    }

    /// A hold on the picture, at a canvas point, with no tool open or in Hide: opens the menu there. A hold over
    /// another screenshot of the edit makes that one active first. Copy words is offered on a word the look found
    /// that no box hides, and anywhere on a screenshot no look has read yet, so the words can always be copied.
    func openHoldMenu(atCanvas canvasPoint: CGPoint) {
        guard
            let target = Self.holdTarget(
                at: canvasPoint, in: Layout.composition(for: document), active: document.activeImageID)
        else { return }
        if target.imageID != document.activeImageID { activateImage(target.imageID) }
        var items: [HoldMenu.Item] = [.arrow, .text, .pen, .hideArea, .crop]
        if holdsWord(at: target.point) { items.append(.copyWords) }
        holdMenu = HoldMenu(canvasPoint: canvasPoint, point: target.point, items: items)
    }

    /// A tap outside the menu puts it away and changes nothing.
    func closeHoldMenu() {
        holdMenu = nil
    }

    /// One tap in the menu. An arrow points at the spot the finger held, a note is centered there with the keyboard
    /// up, and a box hides the area around it. Pen opens Draw with the pen, and Crop opens Crop. Copy words reads the
    /// words around the spot, as the hold itself did before the menu.
    func chooseFromHoldMenu(_ item: HoldMenu.Item) async {
        guard let menu = holdMenu else { return }
        holdMenu = nil
        switch item {
        case .arrow:
            addArrow(pointingAt: menu.point)
        case .text:
            addText(at: PixelPoint(onCanvas(menu.point)))
            open(.text)
        case .pen:
            chooseDrawMode(.pen)
            open(.draw)
        case .hideArea:
            await addRedactionBox(at: menu.point)
        case .crop:
            open(.crop)
        case .copyWords:
            await copyText(atCanvas: menu.canvasPoint)
        }
    }

    /// Whether a hold at `point`, in the active screenshot's pixels, is on words to copy. A finger is wider than a
    /// word is tall, so a word counts from a little way off.
    private func holdsWord(at point: CGPoint) -> Bool {
        let image = document.activeImage
        let crop = Layout.effectiveCrop(image)
        guard crop.cgRect.contains(point) else { return false }
        guard foundWords[image.id] != nil else { return true }
        let reach = max(CGFloat(min(crop.width, crop.height)) * 0.02, 4)
        return tappableWords().contains { $0.cgRect.insetBy(dx: -reach, dy: -reach).contains(point) }
    }

    // MARK: Moving one screenshot

    /// Puts one screenshot of several `offset` away from its place in the arrangement, held on the canvas. Inside a
    /// drag (`beginGesture`, then `endGesture`) the whole drag is one undo step.
    func setImageOffset(_ offset: ImageOffset, of id: UUID) {
        let held = Layout.heldOffset(offset, of: id, in: document)
        apply { $0.updateImage(id) { $0.offset = held } }
    }

    /// Puts every screenshot back where the arrangement has it, as one undo step.
    func resetImagePositions() {
        guard document.hasMovedImages else { return }
        endGesture()
        apply { $0.resetImageOffsets() }
    }

    /// Keeps the words a look found in a screenshot, for taps. Tests give the words directly.
    func rememberWords(_ boxes: [PixelRect], in imageID: UUID) {
        guard let image = document.images.first(where: { $0.id == imageID }) else { return }
        foundWords[imageID] = (boxes, image.orientedSize, image.quarters)
    }

    /// Reads the words of each screenshot that no look has read yet, and hides nothing. A reopened edit, or a new one
    /// with auto-hide off, gets its words for taps this way. One Vision pass a screenshot, one at a time.
    func readWords() async {
        for shot in document.images where foundWords[shot.id] == nil {
            let cache = renderCache
            let turned = await Task.detached(priority: .utility) { cache.orientedImage(of: shot) }.value
            guard let turned, let scan = try? await TextFinder.scan(in: turned) else { continue }
            if foundWords[shot.id] == nil { foundWords[shot.id] = (scan.words, shot.orientedSize, shot.quarters) }
        }
    }

    /// One tap on a gradient in the tray at rest: the backdrop takes it as one undo step. An edit with no backdrop
    /// gets the remembered one's size, shadow and corners.
    func chooseBackdropGradient(_ presetID: String) {
        endGesture()
        apply { document in
            var backdrop = document.backdrop ?? Self.lastBackdrop(in: defaults) ?? Backdrop()
            backdrop.fill = .gradient(presetID: presetID, style: .linear, swapped: false, angle: 0)
            document.backdrop = backdrop
        }
        analytics.track(.backdropChosen(kind: "gradient"))
    }

    /// Removes the backdrop and remembers that choice, so the next new screenshot opens without one.
    func removeBackdrop() {
        endGesture()
        apply { $0.backdrop = nil }
        defaults.set(true, forKey: SettingKey.noBackdrop)
        panel = nil
    }

    /// Remembers the backdrop the user just picked, so the next new screenshot opens with it. That also ends a
    /// remembered Remove. The drag position and the inset stay with this edit (issue #38).
    private func rememberBackdrop() {
        guard var backdrop = history.current.backdrop else { return }
        backdrop.offsetX = 0
        backdrop.offsetY = 0
        backdrop.inset = 0
        guard let data = try? JSONEncoder().encode(backdrop) else { return }
        defaults.set(data, forKey: SettingKey.lastBackdrop)
        defaults.removeObject(forKey: SettingKey.noBackdrop)
    }

    /// Saves a picked photo in the store and leaves the backdrop as it is. Throws when the data is not an image.
    @discardableResult
    func addBackdropPhoto(_ data: Data) async throws -> String {
        let keeping = Self.defaultPhotoIDs(in: defaults)
        return try await Task.detached(priority: .userInitiated) {
            try PhotoBackdropStore.shared.add(data, keeping: keeping)
        }.value
    }

    /// Saves a picked photo, remembers it for next time and makes it the backdrop. It keeps the blur an image backdrop
    /// already had. Throws when the data is not an image, and then the backdrop is left as it was.
    func setBackdropPhoto(_ data: Data) async throws {
        let id = try await addBackdropPhoto(data)
        let blur = document.backdrop?.fill.imageBlur ?? 0
        apply { $0.backdrop?.fill = .photo(photoID: id, blur: blur) }
    }

    /// Deletes a remembered photo from `store`. The open edit's backdrop falls back to the default fill as one undo
    /// step when it used the photo, and the remembered backdrop does the same, so no new screenshot opens on a photo
    /// that is gone. Recent edits keep their own copy of the photo and are not touched. Throws when the files cannot
    /// be deleted, and then nothing changes.
    func deleteBackdropPhoto(_ id: String, from store: PhotoBackdropStore = .shared) throws {
        try store.remove(id: id)
        if case .photo(let photoID, _)? = document.backdrop?.fill, photoID == id {
            apply { $0.backdrop?.fill = Backdrop().fill }
        }
        Self.forgetBackdropPhoto(id, in: defaults)
    }

    /// Swaps the remembered backdrop's fill for the default one when it named photo `id`, and keeps its sliders.
    static func forgetBackdropPhoto(_ id: String, in defaults: UserDefaults) {
        guard var backdrop = lastBackdrop(in: defaults), case .photo(let photoID, _) = backdrop.fill, photoID == id
        else { return }
        backdrop.fill = Backdrop().fill
        if let data = try? JSONEncoder().encode(backdrop) {
            defaults.set(data, forKey: SettingKey.lastBackdrop)
        } else {
            defaults.removeObject(forKey: SettingKey.lastBackdrop)
        }
    }

    /// The remembered backdrop's photo must outlive the photo limit, or the next new screenshot would quietly lose
    /// its image. Every call that adds a photo to the store names it to keep.
    static func defaultPhotoIDs(in defaults: UserDefaults) -> Set<String> {
        if case .photo(let photoID, _)? = lastBackdrop(in: defaults)?.fill { return [photoID] }
        return []
    }

    /// Missing means full strength. `double(forKey:)` would turn that into 0.
    static func storedStrength(in defaults: UserDefaults) -> Double {
        guard let stored = defaults.object(forKey: SettingKey.redactStrength) as? Double else { return 1 }
        return unitRange(stored)
    }

    private static func unitRange(_ value: Double) -> Double { min(max(value, 0), 1) }

    /// Whether a newly opened screenshot gets its private details hidden. On until turned off in Settings.
    static func autoHides(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: SettingKey.autoHide) as? Bool ?? true
    }

    /// The share extension is ended by iOS at about 120 MB, and the look for private details reads the whole picture.
    /// Below this much free memory it is not started.
    static let lowMemoryBytes = 50 * 1_048_576

    /// True in the share extension when little memory is left. Where iOS reports none (0), it is not low.
    static var isMemoryLow: Bool {
        guard SharedContainer.isExtension else { return false }
        let available = os_proc_available_memory()
        return available > 0 && available < lowMemoryBytes
    }

    /// Whether the look for private details runs on a new screenshot: the setting is on and there is memory for it.
    static func shouldAutoHide(in defaults: UserDefaults) -> Bool {
        autoHides(in: defaults) && !isMemoryLow
    }

    /// Tells the user the look for private details was left out for lack of memory, and where to run it.
    func reportAutoHideSkipped() {
        notice = EditorNotice(
            message: "Low on memory, so private details were not hidden. Open Hide and tap Find private to hide them.")
    }

    /// Whether Copy also saves the image to Photos. Off until turned on in Settings.
    static func copySavesToPhotos(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: SettingKey.copySaves)
    }

    /// Whether Copy leaves the editor open, for another copy with a different look. Off: Copy goes back to Home.
    static func copyKeepsEditing(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: SettingKey.copyStays)
    }

    /// Puts the editor's choices back to how a new install has them: no remembered backdrop or Remove, new boxes
    /// blur text under a gray bar at full strength, auto-hide on, Copy only copies and goes back to Home, and the
    /// first-run hint shows again. Recent edits and the usage choice are not touched.
    static func resetChoices(in defaults: UserDefaults) {
        let keys =
            [
                SettingKey.lastBackdrop, SettingKey.noBackdrop, SettingKey.redactStyle, SettingKey.redactScope,
                SettingKey.redactTint, SettingKey.redactStrength, SettingKey.autoHide, SettingKey.copySaves,
                SettingKey.copyStays, SettingKey.drawHint, SettingKey.backdropMarksHint, SettingKey.arrowStyle,
                SettingKey.arrowTint,
                SettingKey.arrowWidth, SettingKey.arrowEdge, SettingKey.textStyle, SettingKey.textFont,
                SettingKey.textAlign,
                SettingKey.textTint,
                SettingKey.textSize, SettingKey.drawMode,
            ] + StrokeKind.allCases.flatMap { [SettingKey.strokeTint($0), SettingKey.strokeWidth($0)] }
        for key in keys { defaults.removeObject(forKey: key) }
    }

    /// The backdrop a new screenshot opens with: none after the user removed it, else the last one picked.
    static func newShotBackdrop(in defaults: UserDefaults) -> Backdrop? {
        defaults.bool(forKey: SettingKey.noBackdrop) ? nil : lastBackdrop(in: defaults)
    }

    static func lastBackdrop(in defaults: UserDefaults) -> Backdrop? {
        guard let data = defaults.data(forKey: SettingKey.lastBackdrop) else { return nil }
        guard var backdrop = try? JSONDecoder().decode(Backdrop.self, from: data) else { return nil }
        backdrop.inset = 0  // an older remembered value may still carry one
        return backdrop
    }

    func setCropAspect(_ aspect: CropAspect) {
        cropAspect = aspect
        let size = document.activeImage.orientedSize
        guard let ratio = aspect.ratio(for: size) else { return }
        apply { $0.activeImage.crop = CropGeometry.centeredRect(ratio: ratio, in: size) }
    }

    func resetCrop() {
        cropAspect = .free
        apply { $0.activeImage.crop = PixelRect($0.activeImage.orientedSize) }
    }

    /// One clockwise quarter turn. The source stays put; the frame and every box move into the new orientation.
    func rotateClockwise() {
        apply { doc in
            let size = doc.activeImage.orientedSize
            doc.activeImage.crop = Orientation.rotateCW(doc.activeImage.crop, in: size)
            doc.activeImage.redactions = doc.activeImage.redactions.map { Orientation.rotateCW($0, in: size) }
            doc.activeImage.arrows = doc.activeImage.arrows.map { Orientation.rotateCW($0, in: size) }
            doc.activeImage.strokes = doc.activeImage.strokes.map { Orientation.rotateCW($0, in: size) }
            doc.activeImage.texts = doc.activeImage.texts.map { Orientation.rotateCW($0, in: size) }
            doc.activeImage.quarters = (Orientation.normalized(doc.activeImage.quarters) + 1) % 4
        }
    }

    /// Reports one export, with what the picture had and a band for how long the edit took.
    func trackExport(_ method: ExportMethod) {
        exportCount += 1
        analytics.track(
            .exported(method, document: document, after: openedAt.duration(to: .now), taps: taps + 1))
        taps = 0
    }

    /// Reports how this edit ended, once. An edit that closes with no export is where the user dropped off. False
    /// when it was already reported, so the editor also closes once.
    @discardableResult
    func trackClosed() -> Bool {
        guard !didTrackClose else { return false }
        didTrackClose = true
        analytics.track(
            .editorClosed(exports: exportCount, edited: canUndo, after: openedAt.duration(to: .now), taps: taps))
        return true
    }

    func exportPNG() async throws -> Data {
        await settle()
        endGesture()
        return try await pngData(of: document)
    }

    /// The PNG of `document`, rendered from this editor's cache, so the burned-in shot is not made twice. In the share
    /// extension (ended by iOS at about 120 MB) the preview and the cache are let go before the PNG is encoded, and
    /// the preview is made again after.
    func pngData(of document: ShotDocument) async throws -> Data {
        let cache = renderCache
        let trims = SharedContainer.isExtension
        let result = await Task.detached(priority: .userInitiated) { [self] () -> Result<Data, any Error> in
            do {
                let image = try Renderer.render(document, cache: cache)
                if trims { await freeMemoryForEncoding() }
                return .success(try Exporter.pngData(image))
            } catch {
                return .failure(error)
            }
        }.value
        if trims {
            lastRender = nil
            scheduleRender()
        }
        switch result {
        case .success(let png): return png
        case .failure(let error): throw ExportError(error)
        }
    }

    private func freeMemoryForEncoding() {
        preview = nil
        renderCache.removeAll()
    }

    // MARK: Redact

    var selectedRedaction: Redaction? {
        guard let id = selectedRedactionID else { return nil }
        return document.activeImage.redactions.first { $0.id == id }
    }

    /// What the picked box does, or what the next box will do when none is picked.
    var activeRedact: (style: RedactStyle, scope: RedactScope, tint: RedactTint, strength: Double) {
        guard let box = selectedRedaction else { return (redactStyle, redactScope, redactTint, redactStrength) }
        return (box.style, RedactScope(box.target), box.tint, box.strength)
    }

    /// Runs box work after any earlier box work, so placements finish in the order they were asked for.
    /// `work` gets `isStale`, true once Undo or Redo ran after the placement was asked for: the result of Vision then
    /// belongs to a document that is gone, so it is dropped (a box would come back after Undo).
    private func placing(
        _ work: @escaping @MainActor @Sendable (_ isStale: @MainActor () -> Bool) async -> Void
    ) async {
        let earlier = placement
        placements += 1
        let epoch = placementEpoch
        let task = Task {
            _ = await earlier?.value
            await work { [self] in epoch != placementEpoch }
            placements -= 1
        }
        placement = task
        await task.value
    }

    /// A look for private details is running or queued. Share waits for it.
    var hasPendingScans: Bool { scansPending > 0 }

    /// The document with every look and box placement finished and no drag open, for an export that renders it later.
    func settledDocument() async -> ShotDocument {
        await settle()
        endGesture()
        return document
    }

    /// Waits for the look for private details and for any box still being placed, so what leaves the editor has them.
    func settle() async {
        while scansPending > 0 || isPlacing {
            if scansPending > 0 {
                _ = await scanTail?.value
            } else {
                _ = await placement?.value
            }
        }
    }

    /// A text box shrinks to the words Vision found. When they cover less than this share of the drawn box, a line
    /// Vision missed could still show inside it, so the user is told.
    static let sparseCoverage = 0.2

    /// Whether `found`, the outline a text box shrank to, covers far less than the box that was drawn.
    static func isSparse(_ found: PixelRect, in drawn: PixelRect) -> Bool {
        Double(found.width) * Double(found.height) < sparseCoverage * Double(drawn.width) * Double(drawn.height)
    }

    /// Tells the user when a text box found far less than they drew, and how to hide it all.
    private func warnIfSparse(_ found: PixelRect, in drawn: PixelRect) {
        guard Self.isSparse(found, in: drawn) else { return }
        notice = EditorNotice(message: "Hid only the words Shott found. Choose Area to hide the whole box.")
    }

    /// Adds a redaction over `rect`, in source pixels, with the current style and scope, and selects it.
    func redact(_ rect: PixelRect) async {
        // The box belongs to the screenshot it was drawn on, whichever one is active when Vision answers.
        let imageID = document.activeImageID
        await placing { [self] isStale in
            let target = await target(for: redactScope, over: rect, in: imageID)
            guard !isStale() else { return }
            let fit = fitted(rect, to: target, in: imageID)
            warnIfSparse(fit, in: rect)
            let redaction = Redaction(
                rect: fit, style: redactStyle, target: target, tint: redactTint,
                strength: redactStrength, drawn: Self.drawnArea(rect, for: target))
            apply { $0.updateImage(imageID) { $0.redactions.append(redaction) } }
            if document.activeImageID == imageID { selection = .redaction(redaction.id) }
            analytics.track(.redactionAdded(style: redaction.style, scope: RedactScope(target)))
        }
    }

    /// For people who don't know a drag draws a box: adds one across the middle of the image, then selects it so it
    /// can be moved and resized. It hides with the current style and scope, like a drawn box.
    func addRedactionBox() async {
        let crop = Layout.effectiveCrop(document.activeImage)
        let width = max(crop.width * 3 / 5, 2 * SelectionGeometry.minimumSide)
        let height = max(min(crop.height / 8, width / 3), 2 * SelectionGeometry.minimumSide)
        let rect = PixelRect(
            x: crop.x + (crop.width - width) / 2, y: crop.y + (crop.height - height) / 2,
            width: min(width, crop.width), height: min(height, crop.height))
        await redact(offsetFromBoxes(rect, in: crop))
    }

    /// Hide area in the hold menu: a box around `center`, in the active screenshot's pixels, kept inside the crop and
    /// picked, so it can be moved and resized. It hides with the current style and scope, like a drawn box.
    func addRedactionBox(at center: CGPoint) async {
        let crop = Layout.effectiveCrop(document.activeImage)
        let width = min(max(crop.width * 2 / 5, 2 * SelectionGeometry.minimumSide), crop.width)
        let height = min(max(min(crop.height / 10, width / 3), 2 * SelectionGeometry.minimumSide), crop.height)
        let x = min(max(Int(center.x.rounded()) - width / 2, crop.x), crop.x + crop.width - width)
        let y = min(max(Int(center.y.rounded()) - height / 2, crop.y), crop.y + crop.height - height)
        await redact(PixelRect(x: x, y: y, width: width, height: height))
    }

    /// `rect`, moved down and to the right in whole steps while it would cover a box exactly. A text box is told apart
    /// by the area it was added over (`drawn`), as it shrinks to its words after that.
    private func offsetFromBoxes(_ rect: PixelRect, in crop: PixelRect) -> PixelRect {
        let step = Stagger.step(in: crop.cgRect).rounded()
        let shift = Stagger.offset(of: rect.cgRect, in: crop.cgRect, step: step) { shift in
            let moved = PixelRect(
                x: rect.x + Int(shift.width), y: rect.y + Int(shift.height), width: rect.width, height: rect.height)
            return document.activeImage.redactions.contains { $0.rect == moved || $0.drawn == moved }
        }
        return PixelRect(
            x: rect.x + Int(shift.width), y: rect.y + Int(shift.height), width: rect.width, height: rect.height)
    }

    /// Sets the style for new boxes. When a box is selected, it switches that box too, as one undo step. A tap on
    /// the style already picked steps its strength instead (blur and pixelate), so the level changes without the
    /// slider.
    func chooseRedactStyle(_ style: RedactStyle) {
        let active = activeRedact
        redactStyle = style
        defaults.set(style.rawValue, forKey: SettingKey.redactStyle)
        if style == active.style, style.takesStrength {
            chooseRedactStrength(Self.nextStrength(after: active.strength))
            return
        }
        guard let selected = selectedRedaction, selected.style != style else { return }
        update(selected.id) { $0.style = style }
    }

    /// The levels a tap on the picked style steps through: the slider's two ends and its middle.
    static let strengthSteps: [Double] = [0, 0.5, 1]

    /// The next level up from `strength`, and the lowest one after the highest.
    static func nextStrength(after strength: Double) -> Double {
        strengthSteps.first { $0 > strength + 0.01 } ?? strengthSteps[0]
    }

    /// Sets how far new blurs spread. When a box is selected, it changes that box too, as one undo step.
    func chooseRedactStrength(_ strength: Double) {
        let clamped = Self.unitRange(strength)
        redactStrength = clamped
        defaults.set(clamped, forKey: SettingKey.redactStrength)
        guard let selected = selectedRedaction, selected.strength != clamped else { return }
        update(selected.id) { $0.strength = clamped }
    }

    /// Sets the wash color. When a box is selected, it recolors that box too, as one undo step.
    func chooseRedactTint(_ tint: RedactTint) {
        redactTint = tint
        defaults.set(tint.storage, forKey: SettingKey.redactTint)
        guard let selected = selectedRedaction, selected.tint != tint else { return }
        update(selected.id) { $0.tint = tint }
    }

    /// Sets what new boxes cover. When a box is selected, it switches that box too. Text finds the words in it.
    func chooseRedactScope(_ scope: RedactScope) async {
        redactScope = scope
        defaults.set(scope.rawValue, forKey: SettingKey.redactScope)
        await placing { [self] isStale in
            guard let selected = selectedRedaction, RedactScope(selected.target) != scope else { return }
            // The screenshot the box is on, fixed before Vision runs: a touch on another card meanwhile changes
            // the active one, not where this result goes.
            let imageID = document.activeImageID
            let whole = selected.drawn ?? selected.rect
            let target = await target(for: scope, over: whole, in: imageID)
            guard !isStale() else { return }
            let rect = fitted(whole, to: target, in: imageID)
            warnIfSparse(rect, in: whole)
            update(selected.id, in: imageID) {
                $0.target = target
                $0.rect = rect
                $0.drawn = Self.drawnArea(whole, for: target)
            }
        }
    }

    /// Starts a move or resize of the selected box. `reshapeSelectedRedaction` follows, then `finishReshape`.
    func beginReshape() {
        beginGesture()
        isReshaping = selectedRedactionID != nil
        if let id = selectedRedactionID { liftMark(.redaction(id)) }
    }

    /// Moves or resizes the selected box during a drag, between `beginReshape` and `finishReshape`.
    func reshapeSelectedRedaction(_ rect: PixelRect) {
        guard let id = selectedRedactionID else { return }
        apply { document in
            guard let index = document.activeImage.redactions.firstIndex(where: { $0.id == id }) else { return }
            document.activeImage.redactions[index].rect = rect
        }
    }

    /// Ends a move or resize as one undo step. A text box finds its words again in the new area, and covers the whole
    /// area when it finds none, so a word it hid before never shows again.
    func finishReshape() async {
        // Decided now, not when the placement runs: a Copy or Back in between ends the gesture and closes the draft.
        guard let selected = selectedRedaction, case .text = selected.target, draft != nil else {
            endGesture()
            return
        }
        let id = selected.id
        let imageID = document.activeImageID
        // Where this move left the box, read now: the placement may run after a later drag has moved it again.
        let shaped = selected.rect
        // The box stays lifted until its words are found again, so the moved area never shows them unhidden.
        let token = holdLiftForPlacement(of: id)
        // The move is one undo step now. A drag that starts while Vision reads opens its own draft, which this call
        // must never commit.
        endGesture()
        defer { if let token { landLift(token) } }
        await placing { [self] isStale in
            let target = await target(for: .text, over: shaped, in: imageID)
            // The box moved again meanwhile: that drag ends with its own look.
            guard !isStale(), redaction(id, in: imageID)?.rect == shaped else { return }
            let rect = fitted(shaped, to: target, in: imageID)
            let refit: (inout ShotDocument) -> Void = { document in
                document.updateImage(imageID) { image in
                    guard let index = image.redactions.firstIndex(where: { $0.id == id }),
                        image.redactions[index].rect == shaped
                    else { return }
                    image.redactions[index].target = target
                    image.redactions[index].rect = rect
                    image.redactions[index].drawn = Self.drawnArea(shaped, for: target)
                }
            }
            // The same step as the move, and not a tap of its own. A draft opened meanwhile that left the box alone
            // gets it too, so undoing that draft never brings back the old words.
            isAutomatic = true
            history.amend(refit)
            isAutomatic = false
            if draft != nil { refit(&draft!) }
        }
    }

    /// Selects the topmost redaction under a source-pixel point, or clears the selection.
    func selectRedaction(at point: CGPoint) {
        selection = document.activeImage.redactions.last { $0.rect.cgRect.contains(point) }.map { .redaction($0.id) }
    }

    /// The stored target for a scope. Text asks Vision for the word boxes once, so rendering never runs it. With no
    /// words in the box it covers the whole box, so a drag always hides what it was drawn over.
    private func target(for scope: RedactScope, over rect: PixelRect, in imageID: UUID) async -> RedactTarget {
        guard scope == .text else { return .area }
        guard let boxes = await wordBoxes(in: rect, of: imageID) else {
            notice = EditorNotice(message: "No text found, so the whole box is hidden.")
            return .area
        }
        return .text(boxes: boxes)
    }

    /// What a box remembers as drawn: the area for a text box, so Area can hide all of it, and nothing for an area box.
    private static func drawnArea(_ area: PixelRect, for target: RedactTarget) -> PixelRect? {
        guard case .text = target else { return nil }
        return area
    }

    /// A text box's outline hugs the words it found, so a box drawn loosely around a line fits that line. An area box
    /// keeps the rect it was drawn with.
    private func fitted(_ rect: PixelRect, to target: RedactTarget, in imageID: UUID) -> PixelRect {
        guard case .text(let boxes) = target,
            let size = document.images.first(where: { $0.id == imageID })?.orientedSize,
            let outline = Redactor.outline(of: boxes, in: size)
        else { return rect }
        return outline
    }

    /// Finds private details in the whole picture (emails, phone and card numbers, codes, keys) and hides each with
    /// the current style, as one undo step. Nothing changes when there are none, so an untouched screenshot still
    /// closes without being kept. A turn made while Vision reads turns the found boxes with the picture. Returns how
    /// many details it hid.
    /// Auto-hidden boxes always use full strength, so a soft blur remembered from earlier never leaves a detail
    /// readable.
    @discardableResult
    func hidePrivateDetails(reportsNone: Bool = false, in imageID: UUID? = nil) async -> Int {
        // The wand is a tap. The look on open is not.
        if reportsNone { taps += 1 }
        return await queueScan(reportsNone: reportsNone, in: imageID ?? document.activeImageID).value
    }

    /// Looks in each of these screenshots in order. All are queued before the first finishes, so Copy, Back or a
    /// switch to another Recent waits for every one, not just the first. Returns how many details it hid.
    @discardableResult
    func hidePrivateDetails(inEach imageIDs: [UUID]) async -> Int {
        let queued = imageIDs.map { queueScan(reportsNone: false, in: $0) }
        var hidden = 0
        for task in queued { hidden += await task.value }
        return hidden
    }

    /// Queues a look at one screenshot behind the looks already queued, and returns at once. A screenshot already
    /// waiting for a look shares it.
    private func queueScan(reportsNone: Bool, in id: UUID) -> Task<Int, Never> {
        if let queued = scans.last(where: { $0.imageID == id }) { return queued.task }
        let earlier = scanTail
        let token = UUID()
        scansPending += 1
        let task = Task { @MainActor [self] in
            _ = await earlier?.value
            let count = await scanForPrivateDetails(reportsNone: reportsNone, in: id)
            scansPending -= 1
            // Leaves the queue in the same step it finishes, so a look asked for right after never shares a done one.
            scans.removeAll { $0.token == token }
            if scans.isEmpty { scanTail = nil }
            return count
        }
        scans.append((token, id, task))
        scanTail = task
        return task
    }

    private func scanForPrivateDetails(reportsNone: Bool, in imageID: UUID) async -> Int {
        isScanning = true
        defer { isScanning = false }
        let started = ContinuousClock.now
        func track(_ outcome: ScanOutcome, count: Int = 0) {
            analytics.track(
                .privateScan(
                    trigger: reportsNone ? .wand : .open, outcome: outcome, count: count,
                    took: started.duration(to: .now)))
        }
        guard let shot = document.images.first(where: { $0.id == imageID }) else { return 0 }
        let quarters = shot.quarters
        let scanned = shot.orientedSize
        let boxes: [PixelRect]
        let cache = renderCache
        do {
            let turned = await Task.detached(priority: .userInitiated) { cache.orientedImage(of: shot) }.value
            guard let image = turned else { throw ImageLoadError.undecodable }
            let scan = try await TextFinder.scan(in: image)
            boxes = scan.sensitive
            // The same pass gives every word, kept for a tap on one of them.
            foundWords[shot.id] = (scan.words, scanned, quarters)
        } catch {
            notice = EditorNotice(
                message: "Couldn't look for private details. Open Hide and tap Find private to try again.")
            track(.failed)
            return 0
        }
        let found = boxes.compactMap { box -> Redaction? in
            guard let rect = Redactor.outline(of: [box], in: scanned) else { return nil }
            return Redaction(
                rect: rect, style: redactStyle, target: .text(boxes: [box]), tint: redactTint, strength: 1)
        }
        // A turn made while Vision read used to drop the result without a word. The found boxes turn with the
        // picture, as every other box does. They go to the screenshot that was read, whichever is active now.
        guard let now = document.images.first(where: { $0.id == shot.id }) else { return 0 }
        let existing = now.redactions
        let added = Orientation.rotateCW(found, in: scanned, quarters: now.quarters - quarters)
            .filter { box in
                // Skipped only when a box already hides the detail itself. Sitting inside a text box's outline is
                // not enough: that box hides its own words and nothing else.
                guard case .text(let words) = box.target else { return true }
                return !existing.contains { old in words.allSatisfy(old.hides) }
            }
        guard !added.isEmpty else {
            if reportsNone { notice = EditorNotice(message: "No private details found.") }
            track(.none)
            return 0
        }
        isAutomatic = true
        apply { $0.updateImage(shot.id) { $0.redactions.append(contentsOf: added) } }
        isAutomatic = false
        notice = EditorNotice(
            message: added.count == 1 ? "Hid 1 private detail" : "Hid \(added.count) private details")
        track(.hidden, count: added.count)
        return added.count
    }

    private func wordBoxes(in rect: PixelRect, of imageID: UUID) async -> [PixelRect]? {
        pendingSelection = rect
        defer { pendingSelection = nil }
        guard let shot = document.images.first(where: { $0.id == imageID }) else { return nil }
        let quarters = shot.quarters
        let scanned = shot.orientedSize
        let cache = renderCache
        let turned = await Task.detached(priority: .userInitiated) { cache.orientedImage(of: shot) }.value
        guard let image = turned else { return nil }
        let found = try? await TextFinder.wordBoxes(in: image, rect: rect)
        guard let found, !found.isEmpty else { return nil }
        // A turn made while Vision read moves the boxes into the frame the picture has now, as the
        // private-detail scan does, so the box is fitted against the words it was drawn over.
        guard let now = document.images.first(where: { $0.id == imageID }) else { return nil }
        return Orientation.rotateCW(found, in: scanned, quarters: now.quarters - quarters)
    }

    /// The box with this id on the screenshot with this id.
    private func redaction(_ id: UUID, in imageID: UUID) -> Redaction? {
        document.images.first(where: { $0.id == imageID })?.redactions.first { $0.id == id }
    }

    /// Changes a box on the active screenshot, or on the one named by `imageID`.
    private func update(_ id: UUID, in imageID: UUID? = nil, _ change: (inout Redaction) -> Void) {
        apply { document in
            document.updateImage(imageID ?? document.activeImageID) { image in
                guard let index = image.redactions.firstIndex(where: { $0.id == id }) else { return }
                change(&image.redactions[index])
            }
        }
    }

    func deleteSelectedRedaction() {
        guard let id = selectedRedactionID else { return }
        apply { $0.activeImage.redactions.removeAll { $0.id == id } }
        selection = nil
    }

    // MARK: Arrow

    var selectedArrow: Arrow? {
        guard let id = selectedArrowID else { return nil }
        return document.activeImage.arrows.first { $0.id == id }
    }

    /// How the picked arrow looks, or how the next arrow will look when none is picked.
    var activeArrow: (style: ArrowStyle, tint: RedactTint, width: Double) {
        guard let arrow = selectedArrow else { return (arrowStyle, arrowTint, arrowWidth) }
        return (arrow.style, arrow.tint, arrow.width)
    }

    /// The picked arrow's edge, or the next arrow's when none is picked. Nil is the automatic edge.
    var activeArrowEdge: RedactTint? {
        guard let arrow = selectedArrow else { return arrowEdge }
        return arrow.edge
    }

    /// Picks an arrow, or lets go of the picked one.
    func selectArrow(_ id: UUID?) {
        if let id {
            selection = .arrow(id)
        } else if selectedArrowID != nil {
            selection = nil
        }
    }

    /// Starts drawing an arrow at `point`, in image pixels, with the current look. `setArrow` follows as the finger
    /// moves, then `finishArrowGesture`. The whole drag is one undo step.
    @discardableResult
    func beginArrow(at point: PixelPoint) -> Arrow {
        beginGesture()
        let arrow = Arrow(
            start: point, end: point, style: arrowStyle, width: arrowWidth, tint: arrowTint, edge: arrowEdge)
        apply { $0.activeImage.arrows.append(arrow) }
        selection = .arrow(arrow.id)
        isReshaping = true
        drawingArrowID = arrow.id
        liftMark(.arrow(arrow.id))
        return arrow
    }

    /// Picks an arrow and starts moving or bending it. Returns it as it is now, or nil when it is gone.
    @discardableResult
    func beginArrowReshape(_ id: UUID) -> Arrow? {
        guard let arrow = document.activeImage.arrows.first(where: { $0.id == id }) else { return nil }
        beginGesture()
        selection = .arrow(id)
        isReshaping = true
        liftMark(.arrow(id))
        return arrow
    }

    /// Puts `arrow` in place of the one with its id. Inside a drag it is part of that drag's undo step, and outside
    /// one it is a step of its own.
    func setArrow(_ arrow: Arrow) {
        updateArrow(arrow.id) { $0 = arrow }
    }

    /// Ends a draw, a move or a bend as one undo step. An arrow left too short to see is removed.
    func finishArrowGesture() {
        if let arrow = selectedArrow, arrow.length < ArrowGeometry.minimumLength {
            apply { $0.activeImage.arrows.removeAll { $0.id == arrow.id } }
            selection = nil
        } else if let arrow = selectedArrow, arrow.id == drawingArrowID {
            analytics.track(.markAdded(.arrow, place: place(of: arrow.start)))
        }
        drawingArrowID = nil
        endGesture()
    }

    /// Drops the arrow being drawn, when a second finger turns the drag into a pinch or a pan.
    func cancelArrowDrawing() {
        drawingArrowID = nil
        if let id = selectedArrowID {
            apply { $0.activeImage.arrows.removeAll { $0.id == id } }
            selection = nil
        }
        endGesture()
    }

    /// For people who don't know a drag draws an arrow: adds one across the middle of the image and picks it, so it
    /// can be moved and bent. An arrow added exactly over another would hide it, so it steps down and to the right
    /// until it no longer does (see `Stagger`).
    func addArrow() {
        let crop = Layout.effectiveCrop(document.activeImage).cgRect
        let start = PixelPoint(x: crop.minX + crop.width * 0.3, y: crop.minY + crop.height * 0.6)
        let end = PixelPoint(x: crop.minX + crop.width * 0.7, y: crop.minY + crop.height * 0.4)
        let shape = CGRect(x: start.x, y: end.y, width: end.x - start.x, height: start.y - end.y)
        let shift = Stagger.offset(of: shape, in: crop, step: Stagger.step(in: crop)) { shift in
            document.activeImage.arrows.contains {
                abs($0.start.x - (start.x + shift.width)) <= 1 && abs($0.start.y - (start.y + shift.height)) <= 1
                    && abs($0.end.x - (end.x + shift.width)) <= 1 && abs($0.end.y - (end.y + shift.height)) <= 1
            }
        }
        let arrow = Arrow(
            start: PixelPoint(x: start.x + shift.width, y: start.y + shift.height),
            end: PixelPoint(x: end.x + shift.width, y: end.y + shift.height),
            style: arrowStyle, width: arrowWidth, tint: arrowTint, edge: arrowEdge)
        apply { $0.activeImage.arrows.append(arrow) }
        selection = .arrow(arrow.id)
        analytics.track(.markAdded(.arrow, place: place(of: arrow.start)))
    }

    /// Arrow in the hold menu: an arrow whose head is on `point`, in the active screenshot's turned frame, picked so
    /// it can be aimed and bent. Its tail runs down and to the left, or the other way where the canvas ends. One undo
    /// step.
    func addArrow(pointingAt point: CGPoint) {
        endGesture()
        let crop = Layout.effectiveCrop(document.activeImage).cgRect
        let bounds = canvasBounds
        let head = onCanvas(point)
        let reach = min(crop.width, crop.height) * 0.22
        let tail = CGPoint(
            x: head.x - reach < bounds.minX ? head.x + reach : head.x - reach,
            y: head.y + reach > bounds.maxY ? head.y - reach : head.y + reach)
        let arrow = Arrow(
            start: PixelPoint(onCanvas(tail)), end: PixelPoint(head), style: arrowStyle, width: arrowWidth,
            tint: arrowTint, edge: arrowEdge)
        apply { $0.activeImage.arrows.append(arrow) }
        selection = .arrow(arrow.id)
        analytics.track(.markAdded(.arrow, place: place(of: arrow.end)))
    }

    /// Sets the style for new arrows. When an arrow is picked, it switches that arrow too, as one undo step.
    func chooseArrowStyle(_ style: ArrowStyle) {
        arrowStyle = style
        defaults.set(style.rawValue, forKey: SettingKey.arrowStyle)
        guard let selected = selectedArrow, selected.style != style else { return }
        updateArrow(selected.id) { $0.style = style }
    }

    /// Sets the color for new arrows. When an arrow is picked, it recolors that arrow too, as one undo step.
    func chooseArrowTint(_ tint: RedactTint) {
        arrowTint = tint
        defaults.set(tint.storage, forKey: SettingKey.arrowTint)
        guard let selected = selectedArrow, selected.tint != tint else { return }
        updateArrow(selected.id) { $0.tint = tint }
    }

    /// Sets the edge color for new arrows, nil for the automatic edge. When an arrow is picked, it changes that
    /// arrow's edge too, as one undo step.
    func chooseArrowEdge(_ edge: RedactTint?) {
        arrowEdge = edge
        if let edge {
            defaults.set(edge.storage, forKey: SettingKey.arrowEdge)
        } else {
            defaults.removeObject(forKey: SettingKey.arrowEdge)
        }
        guard let selected = selectedArrow, selected.edge != edge else { return }
        updateArrow(selected.id) { $0.edge = edge }
    }

    /// Sets how thick new arrows are, 0...1. When an arrow is picked, it changes that arrow too.
    func chooseArrowWidth(_ width: Double) {
        let clamped = Self.unitRange(width)
        arrowWidth = clamped
        defaults.set(clamped, forKey: SettingKey.arrowWidth)
        guard let selected = selectedArrow, selected.width != clamped else { return }
        updateArrow(selected.id) { $0.width = clamped }
    }

    func deleteSelectedArrow() {
        guard let id = selectedArrowID else { return }
        apply { $0.activeImage.arrows.removeAll { $0.id == id } }
        selection = nil
    }

    private func updateArrow(_ id: UUID, _ change: (inout Arrow) -> Void) {
        apply { document in
            guard let index = document.activeImage.arrows.firstIndex(where: { $0.id == id }) else { return }
            change(&document.activeImage.arrows[index])
        }
    }

    // MARK: Drawing

    var selectedStroke: Stroke? {
        guard let id = selectedStrokeID else { return nil }
        return document.activeImage.strokes.first { $0.id == id }
    }

    /// How the picked line looks, or how the next line of the current mode's kind will look when none is picked.
    var activeStroke: (kind: StrokeKind, tint: RedactTint, width: Double) {
        if let stroke = selectedStroke { return (stroke.kind, stroke.tint, stroke.width) }
        let kind = drawMode.strokeKind ?? .pen
        return (kind, strokeTints[kind] ?? .coral, strokeWidths[kind] ?? Stroke.defaultWidth)
    }

    /// The short side of the whole turned picture, which sets how thick lines are.
    private var shortSide: Double {
        let size = document.activeImage.orientedSize
        return Double(min(size.width, size.height))
    }

    /// Switches what a drag does in the Draw tool. A pick lets go, since the new mode's controls are not for it.
    func chooseDrawMode(_ mode: DrawMode) {
        selection = nil
        rememberDrawMode(mode)
    }

    private func rememberDrawMode(_ mode: DrawMode) {
        drawMode = mode
        defaults.set(mode.rawValue, forKey: SettingKey.drawMode)
    }

    /// Adds a line the finger drew through `points`, in image pixels, with the current mode's look, as one undo step.
    /// The points are simplified first, so a saved edit stays small.
    func addStroke(_ points: [PixelPoint]) {
        guard let kind = drawMode.strokeKind, !points.isEmpty else { return }
        let stroke = Stroke(
            kind: kind, points: StrokeGeometry.simplified(points), width: strokeWidths[kind] ?? Stroke.defaultWidth,
            tint: strokeTints[kind] ?? .coral)
        selection = nil
        apply { $0.activeImage.strokes.append(stroke) }
        analytics.track(.markAdded(MarkKind(kind), place: place(of: points[0])))
    }

    /// Picks a line, or lets go of the picked one. The Draw tool switches to the line's kind, so its controls are the
    /// line's.
    func selectStroke(_ id: UUID?) {
        guard let id else {
            if selectedStrokeID != nil { selection = nil }
            return
        }
        guard let stroke = document.activeImage.strokes.first(where: { $0.id == id }) else { return }
        selection = .stroke(id)
        rememberDrawMode(DrawMode(stroke.kind))
    }

    /// A tap on the image in the Draw tool, at `point` in image pixels, `reach` pixels around it. On a line it picks
    /// the line, and on an arrow it opens the Arrow tool on it. Elsewhere it lets go of what is picked, or with nothing picked the pen and the
    /// marker leave a dot. The eraser takes away what it touches.
    func tapInDraw(at point: PixelPoint, reach: Double) {
        if drawMode == .eraser {
            beginErasing()
            erase(at: point, reach: reach)
            endGesture()
            return
        }
        if let stroke = topStroke(at: point, reach: reach) {
            selectStroke(stroke.id)
        } else if let arrow = document.activeImage.arrows.last(where: { touches($0, at: point, reach: reach) }) {
            // The panel first: it lets go of a pick that is not its tool's.
            panel = .arrow
            selection = .arrow(arrow.id)
        } else if selection != nil {
            selection = nil
        } else {
            addStroke([point])
        }
    }

    /// The line drawn on top at `point`: pens are drawn over markers, and later lines over earlier ones.
    private func topStroke(at point: PixelPoint, reach: Double) -> Stroke? {
        for kind in [StrokeKind.pen, .marker] {
            if let stroke = document.activeImage.strokes.last(where: {
                $0.kind == kind && StrokeGeometry.touches($0, at: point, reach: reach, shortSide: shortSide)
            }) {
                return stroke
            }
        }
        return nil
    }

    private func touches(_ arrow: Arrow, at point: PixelPoint, reach: Double) -> Bool {
        let half = ArrowGeometry.lineWidth(arrow.width, shortSide: shortSide) / 2
        return Double(StrokeGeometry.distance(from: point.cgPoint, to: arrow.curve.samples(24))) <= half + reach
    }

    /// Starts an eraser drag. What `erase(at:reach:)` takes away until `endGesture` is one undo step.
    func beginErasing() {
        beginGesture()
        selection = nil
    }

    /// Takes away every line and arrow within `reach` image pixels of `point`.
    func erase(at point: PixelPoint, reach: Double) {
        let strokes = Set(
            document.activeImage.strokes.filter {
                StrokeGeometry.touches($0, at: point, reach: reach, shortSide: shortSide)
            }
            .map(\.id))
        let arrows = Set(document.activeImage.arrows.filter { touches($0, at: point, reach: reach) }.map(\.id))
        guard !strokes.isEmpty || !arrows.isEmpty else { return }
        apply { document in
            document.activeImage.strokes.removeAll { strokes.contains($0.id) }
            document.activeImage.arrows.removeAll { arrows.contains($0.id) }
        }
    }

    /// Picks a line and starts moving it. Returns it as it is now, or nil when it is gone. `setStroke` follows as
    /// the finger moves, then `endGesture`: the whole drag is one undo step.
    @discardableResult
    func beginStrokeMove(_ id: UUID) -> Stroke? {
        guard let stroke = document.activeImage.strokes.first(where: { $0.id == id }) else { return nil }
        beginGesture()
        selection = .stroke(id)
        isReshaping = true
        liftMark(.stroke(id))
        return stroke
    }

    /// Puts `stroke` in place of the one with its id.
    func setStroke(_ stroke: Stroke) {
        updateStroke(stroke.id) { $0 = stroke }
    }

    /// Sets the color for new lines of the current kind. When a line is picked, it recolors that line too, as one
    /// undo step.
    func chooseStrokeTint(_ tint: RedactTint) {
        let kind = activeStroke.kind
        strokeTints[kind] = tint
        defaults.set(tint.storage, forKey: SettingKey.strokeTint(kind))
        guard let selected = selectedStroke, selected.tint != tint else { return }
        updateStroke(selected.id) { $0.tint = tint }
    }

    /// Sets how thick new lines of the current kind are, 0...1. When a line is picked, it changes that line too.
    func chooseStrokeWidth(_ width: Double) {
        let kind = activeStroke.kind
        let clamped = Self.unitRange(width)
        strokeWidths[kind] = clamped
        defaults.set(clamped, forKey: SettingKey.strokeWidth(kind))
        guard let selected = selectedStroke, selected.width != clamped else { return }
        updateStroke(selected.id) { $0.width = clamped }
    }

    func deleteSelectedStroke() {
        guard let id = selectedStrokeID else { return }
        apply { $0.activeImage.strokes.removeAll { $0.id == id } }
        selection = nil
    }

    private func updateStroke(_ id: UUID, _ change: (inout Stroke) -> Void) {
        apply { document in
            guard let index = document.activeImage.strokes.firstIndex(where: { $0.id == id }) else { return }
            change(&document.activeImage.strokes[index])
        }
    }

    // MARK: Text notes

    var selectedText: TextNote? {
        guard let id = selectedTextID else { return nil }
        return document.activeImage.texts.first { $0.id == id }
    }

    /// How the picked note looks, or how the next note will look when none is picked.
    var activeText: (style: TextStyle, font: TextFont, align: TextAlign, tint: RedactTint, size: Double) {
        guard let note = selectedText else { return (textStyle, textFont, textAlign, textTint, textSize) }
        return (note.style, note.font, note.align, note.tint, note.size)
    }

    /// Picks a note, or lets go of the picked one.
    func selectText(_ id: UUID?) {
        if let id {
            selection = .text(id)
        } else if selectedTextID != nil {
            selection = nil
        }
    }

    /// Adds a note holding the placeholder at `point`, in image pixels, with the current look, and picks it. Nothing is
    /// typed yet and no keyboard opens: the words are edited later (`editText`). One undo step.
    @discardableResult
    func addText(at point: PixelPoint) -> TextNote {
        endGesture()
        let note = TextNote(
            string: TextNote.placeholder, center: point, size: textSize, style: textStyle, font: textFont,
            align: textAlign, tint: textTint)
        apply { $0.activeImage.texts.append(note) }
        selection = .text(note.id)
        // The note the Text tool opens with is Shott's own step, not one the user added.
        if !isAutomatic { analytics.track(.markAdded(.note, place: place(of: point))) }
        return note
    }

    /// Whether the note being typed in still holds the placeholder, so the text view on the canvas selects it and
    /// typing replaces it.
    var isEditingPlaceholder: Bool {
        guard let id = editingTextID else { return false }
        return document.activeImage.texts.first { $0.id == id }?.string == TextNote.placeholder
    }

    /// For people who don't tap the image: adds a note in the middle of the picture. A note added exactly over
    /// another would hide it, so it steps down and to the right until it no longer does.
    func addTextInView() {
        let crop = Layout.effectiveCrop(document.activeImage).cgRect
        let center = CGPoint(x: crop.midX, y: crop.midY)
        let shift = Stagger.offset(
            of: CGRect(x: center.x, y: center.y, width: 1, height: 1), in: crop, step: Stagger.step(in: crop)
        ) { shift in
            document.activeImage.texts.contains {
                abs($0.center.x - (center.x + shift.width)) <= 1 && abs($0.center.y - (center.y + shift.height)) <= 1
            }
        }
        addText(at: PixelPoint(x: center.x + shift.width, y: center.y + shift.height))
    }

    /// Starts typing in a note, on the canvas. The note is lifted off the preview for the whole typing, as a drag lifts it: the canvas shows its own
    /// layer under the text view the words are typed in, so a letter draws the note alone and never the whole picture.
    func editText(_ id: UUID) {
        guard editingTextID != id, document.activeImage.texts.contains(where: { $0.id == id }) else { return }
        endGesture()
        beginGesture()
        selection = .text(id)
        editingTextID = id
        liftMark(.text(id))
    }

    /// Replaces the words of the note being typed in. The note's lifted layer follows as each letter is typed.
    func setTextString(_ string: String) {
        guard let id = editingTextID else { return }
        updateText(id) { $0.string = string }
    }

    /// Ends the typing as one undo step. A note left empty is removed.
    func finishEditingText() {
        guard isEditingText else { return }
        endGesture()
    }

    /// Picks a note and starts moving, sizing or turning it. Returns it as it is now, or nil when it is gone.
    @discardableResult
    func beginTextReshape(_ id: UUID) -> TextNote? {
        guard let note = document.activeImage.texts.first(where: { $0.id == id }) else { return nil }
        if editingTextID != id { selection = .text(id) }
        beginGesture()
        isReshaping = true
        // The note being typed in is already lifted. A new lift would drop its layer and blank it out for a render.
        if editingTextID != id { liftMark(.text(id)) }
        return note
    }

    /// Puts `note` in place of the one with its id. Inside a drag it is part of that drag's undo step, and outside
    /// one it is a step of its own.
    func setText(_ note: TextNote) {
        updateText(note.id) { $0 = note }
    }

    /// Ends a move, a size or a turn as one undo step. While typing, the move stays part of the typing's step, and the
    /// note stays lifted until the typing ends.
    func finishTextGesture() {
        if isEditingText {
            isReshaping = false
        } else {
            endGesture()
        }
    }

    /// Sets the style for new notes. When a note is picked, it switches that note too, as one undo step.
    func chooseTextStyle(_ style: TextStyle) {
        textStyle = style
        defaults.set(style.rawValue, forKey: SettingKey.textStyle)
        guard let selected = selectedText, selected.style != style else { return }
        updateText(selected.id) { $0.style = style }
    }

    func chooseTextFont(_ font: TextFont) {
        textFont = font
        defaults.set(font.rawValue, forKey: SettingKey.textFont)
        guard let selected = selectedText, selected.font != font else { return }
        updateText(selected.id) { $0.font = font }
    }

    func chooseTextAlign(_ align: TextAlign) {
        textAlign = align
        defaults.set(align.rawValue, forKey: SettingKey.textAlign)
        guard let selected = selectedText, selected.align != align else { return }
        updateText(selected.id) { $0.align = align }
    }

    func chooseTextTint(_ tint: RedactTint) {
        textTint = tint
        defaults.set(tint.storage, forKey: SettingKey.textTint)
        guard let selected = selectedText, selected.tint != tint else { return }
        updateText(selected.id) { $0.tint = tint }
    }

    /// Sets how big new notes are, 0...1. When a note is picked, it changes that note too, up to the size where it
    /// still fits the picture.
    func chooseTextSize(_ size: Double) {
        let remembered = Self.unitRange(size)
        textSize = remembered
        defaults.set(remembered, forKey: SettingKey.textSize)
        guard let selected = selectedText else { return }
        let fitted = clampedTextSize(size, for: selected)
        guard selected.size != fitted else { return }
        updateText(selected.id) { $0.size = fitted }
    }

    /// `size` held between the smallest note and the biggest that still fits the canvas: the picture with its
    /// backdrop, since a note can sit on the backdrop. With no backdrop and one screenshot that is the visible part of
    /// the picture. A note that already overflows, with long words, may still shrink and is never forced smaller.
    func clampedTextSize(_ size: Double, for note: TextNote) -> Double {
        let oriented = document.activeImage.orientedSize
        let largest = TextNoteLayout.largestSize(
            of: note, fitting: canvasBounds.size, shortSide: Double(min(oriented.width, oriented.height)))
        return min(max(size, 0), max(largest, note.size))
    }

    /// Removes the picked note as one undo step. Typing in it ends first.
    func deleteSelectedText() {
        guard let id = selectedTextID else { return }
        finishEditingText()
        guard document.activeImage.texts.contains(where: { $0.id == id }) else { return }
        apply { $0.activeImage.texts.removeAll { $0.id == id } }
        selection = nil
    }

    private func updateText(_ id: UUID, _ change: (inout TextNote) -> Void) {
        apply { document in
            guard let index = document.activeImage.texts.firstIndex(where: { $0.id == id }) else { return }
            change(&document.activeImage.texts[index])
        }
    }

    // MARK: Text

    /// Reads the text and QR codes in `rect`, in source pixels, as the picture shows them: with every box burned in,
    /// so text a box hides never reaches the clipboard. The editor copies the result.
    func recognize(_ rect: PixelRect) async {
        pendingSelection = rect
        await settle()
        let shot = document.activeImage
        let cache = renderCache
        // The picture shows the crop, so the text is read from the same burned-in crop the preview holds. Reading
        // the whole turned picture would replace that cache entry, and the next render would burn it in again.
        let crop = Layout.effectiveCrop(shot)
        let visible = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            try? Renderer.burned(shot, crop: crop, cache: cache)
        }.value
        var items: [RecognizedItem]?
        // Never fall back to the original: a picture that could not be burned in reads as empty. Text outside the
        // crop is not in the picture, so it is not read.
        let local = CGRect(x: rect.x - crop.x, y: rect.y - crop.y, width: rect.width, height: rect.height)
            .intersection(CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
        if let visible, !local.isNull, local.width >= 1, local.height >= 1 {
            let inCrop = PixelRect(
                x: Int(local.minX), y: Int(local.minY), width: Int(local.width), height: Int(local.height))
            items = try? await TextFinder.recognize(in: visible, rect: inCrop)
        }
        pendingSelection = nil
        guard let copy = RecognizedCopy(items ?? []) else {
            notice = EditorNotice(message: "No text or QR code found there.")
            return
        }
        recognized = copy
        analytics.track(.textCopied(lineCount: copy.lineCount))
        recognizedExpiry?.cancel()
        recognizedExpiry = nil
        // Nothing else takes the bar away, and it would sit over the image for good.
        recognizedExpiry = Task { [weak self, recognizedLifetime] in
            try? await Task.sleep(for: recognizedLifetime)
            guard !Task.isCancelled else { return }
            self?.recognized = nil
        }
    }

    // MARK: Marks on the canvas

    /// The whole canvas, the backdrop included, in the active screenshot's turned frame: image pixels, which may run
    /// past the picture on every side. Marks are kept on it, so a handle never leaves the screen. A tilted card's
    /// canvas is the upright box around it. Without a backdrop, one screenshot's canvas is its crop.
    var canvasBounds: CGRect {
        let composition = Layout.composition(for: document)
        guard let placement = composition.placement(of: document.activeImageID) else {
            return Layout.effectiveCrop(document.activeImage).cgRect
        }
        let size = composition.size
        let corners = [
            CGPoint.zero, CGPoint(x: size.width, y: 0), CGPoint(x: size.width, y: size.height),
            CGPoint(x: 0, y: size.height),
        ].map(placement.imagePoint(of:))
        let xs = corners.map(\.x), ys = corners.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    /// `point`, in the active screenshot's turned frame, held on the canvas.
    func onCanvas(_ point: CGPoint) -> CGPoint {
        let bounds = canvasBounds
        return CGPoint(
            x: min(max(point.x, bounds.minX), bounds.maxX), y: min(max(point.y, bounds.minY), bounds.maxY))
    }

    /// Whether a mark that starts at `point` starts on the active screenshot or on the backdrop around it.
    private func place(of point: PixelPoint) -> MarkPlace {
        Layout.effectiveCrop(document.activeImage).cgRect.contains(point.cgPoint) ? .image : .backdrop
    }

    /// Whether a line, an arrow or a note of the active screenshot is within `reach` image pixels of a canvas point. A
    /// mark can lie over another screenshot, and a touch on it keeps its own screenshot active.
    func activeMarkTouches(canvasPoint: CGPoint, reach: Double) -> Bool {
        guard let placement = Layout.composition(for: document).placement(of: document.activeImageID) else {
            return false
        }
        let point = PixelPoint(placement.imagePoint(of: canvasPoint))
        let image = document.activeImage
        return topStroke(at: point, reach: reach) != nil
            || image.arrows.contains { touches($0, at: point, reach: reach) }
            || image.texts.contains {
                TextNoteLayout($0, shortSide: shortSide).contains(point.cgPoint, margin: CGFloat(reach))
            }
    }

    /// Where a point of the active screenshot's turned frame lands on the canvas. A press takes this when it starts,
    /// so a screenshot made active before the hold ends cannot change what the press meant.
    func canvasPoint(ofActiveImagePoint point: CGPoint) -> CGPoint {
        Layout.composition(for: document).placement(of: document.activeImageID)?.canvasPoint(of: point) ?? point
    }

    /// The screenshot under a canvas point and the point in its turned frame. The topmost card wins. Off every
    /// card, it is the active screenshot, which then clamps the point into its crop.
    static func holdTarget(
        at canvasPoint: CGPoint, in composition: Composition, active: UUID
    ) -> (imageID: UUID, point: CGPoint)? {
        guard let placement = composition.placement(at: canvasPoint) ?? composition.placement(of: active) else {
            return nil
        }
        return (placement.imageID, placement.imagePoint(of: canvasPoint))
    }

    /// Reads a small patch around a canvas point. Copy words in the hold menu uses this. A point over another
    /// screenshot of the edit makes that one active and reads it.
    func copyText(atCanvas canvasPoint: CGPoint) async {
        guard
            let target = Self.holdTarget(
                at: canvasPoint, in: Layout.composition(for: document), active: document.activeImageID)
        else { return }
        if target.imageID != document.activeImageID { activateImage(target.imageID) }
        let point = target.point
        let crop = Layout.effectiveCrop(document.activeImage)
        let width = max(min(crop.width / 3, crop.width), 1)
        let height = max(min(crop.height / 6, crop.height), 1)
        let x = min(max(Int(point.x.rounded()) - width / 2, crop.x), crop.x + crop.width - width)
        let y = min(max(Int(point.y.rounded()) - height / 2, crop.y), crop.y + crop.height - height)
        await recognize(PixelRect(x: x, y: y, width: width, height: height))
    }

    func joinRecognizedLines() {
        recognized = recognized?.joiningLines()
    }

    /// Keeps the edit in Recent. The first save makes the entry and later saves update it. Saves run one after the
    /// other: Copy saves while Back or the app going to the background saves too, and two first saves at once each
    /// made their own entry.
    @discardableResult
    func saveToRecents() async -> Bool {
        endGesture()
        let earlier = saving
        let task = Task<Bool, Never> {
            _ = await earlier?.value
            await settle()
            return await writeToRecents()
        }
        saving = task
        return await task.value
    }

    /// The share extension can be ended by iOS at any time, and nothing is saved before Back or Copy. So a second after
    /// the last undo step the edit is kept in Recent, and an ended extension loses at most a step. A drag or a note
    /// being typed is left alone: its end is an undo step of its own.
    private func scheduleAutosave() {
        autosave?.cancel()
        autosave = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, draft == nil, editingTextID == nil else { return }
            await saveToRecents()
        }
    }

    private func writeToRecents() async -> Bool {
        let document = document
        if recentID != nil, document == keptDocument { return true }
        guard let edit = try? await recents.save(document, id: recentID, cache: renderCache) else { return false }
        recentID = edit.id
        keptDocument = document
        return true
    }

    /// Keeps the edit in Recent when it has changes. Every way out of the editor calls this (Back, Copy, the app
    /// going to the background, another image taking the editor's place), so leaving never loses work. An untouched
    /// screenshot leaves nothing behind. False when the edit could not be written.
    @discardableResult
    func keepEdits() async -> Bool {
        finishEditingText()
        guard canUndo || isPlacing else { return true }
        if !canUndo {
            await settle()
            guard canUndo else { return true }
        }
        return await saveToRecents()
    }

    /// Keeps the edit when the app goes to the background, and asks iOS to wait for it. A process is suspended
    /// seconds after it leaves the screen, and a save cut short there leaves a Recent with no document.
    func keepEditsBeforeSuspension() {
        finishEditingText()
        guard canUndo || isPlacing else { return }
        let save = Task { await keepEdits() }
        // Sendable, so the block carries no main-actor isolation: iOS calls it on a background queue.
        let wait: @Sendable (Bool) -> Void = { expired in
            guard !expired else { return }
            let done = DispatchSemaphore(value: 0)
            Task {
                _ = await save.value
                done.signal()
            }
            done.wait()
        }
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Keep the edit in Recent", using: wait)
    }

    /// Recent edits other than this one, newest first, for the stack button. Empty until `reloadRecentEdits` runs.
    private(set) var recentEdits: [RecentEdit] = []

    func reloadRecentEdits() async {
        // The share extension edits one screenshot: an edit of several would decode past its memory limit.
        recentEdits = await recents.list(maxImages: SharedContainer.isExtension ? 1 : nil)
    }

    var hasOtherRecentEdits: Bool { recentEdits.contains { $0.id != recentID } }

    /// A new editor for another Recent edit. This edit is kept in Recent first when it has changes. Returns nil when the
    /// chosen edit can no longer be loaded, so the caller stays where it is.
    func switched(to id: UUID) async -> EditorModel? {
        if canUndo || isPlacing { await keepEdits() }
        let keeping = Self.defaultPhotoIDs(in: defaults)
        // The share extension is ended by iOS at about 120 MB, so it opens another Recent at its own budget.
        let pixelBudget = SharedContainer.isExtension ? ImageLoader.extensionPixelCount : ImageLoader.maxPixelCount
        guard id != recentID, let document = try? await recents.load(id, keeping: keeping, pixelBudget: pixelBudget)
        else { return nil }
        return EditorModel(
            document: document, recentID: id, defaults: defaults, previewMaxPixel: previewMaxPixel, recents: recents,
            analytics: analytics)
    }

    /// What the preview renders, and the held lift whose mark it leaves out. While cropping, the canvas shows the
    /// active screenshot alone and whole, so the crop handles have somewhere to go. Every other tool shows the edit as
    /// it will export, backdrop included, less the mark a drag holds.
    private var renderRequest: (document: ShotDocument, heldToken: Int?) {
        guard isCropping else {
            guard let lift, lift.isHeld else { return (document, nil) }
            var input = document
            input.updateImage(lift.imageID) { image in
                switch lift.mark {
                case .redaction(let id): image.redactions.removeAll { $0.id == id }
                case .stroke(let id): image.strokes.removeAll { $0.id == id }
                case .arrow(let id): image.arrows.removeAll { $0.id == id }
                case .text(let id): image.texts.removeAll { $0.id == id }
                }
            }
            return (input, lift.token)
        }
        var image = document.activeImage
        image.crop = PixelRect(image.orientedSize)
        return (ShotDocument(images: [image]), nil)
    }

    private func cancelPendingCommit() {
        pendingCommit?.cancel()
        pendingCommit = nil
    }

    /// Latest wins: while a render runs, newer requests only mark the input stale, and the loop renders whatever is current next.
    private func scheduleRender() {
        guard renderTask == nil else { return }
        renderTask = Task { [weak self] in await self?.renderLoop() }
    }

    private func renderLoop() async {
        while true {
            let (input, heldToken) = renderRequest
            // A lift that has landed is let go once a preview with its mark shows.
            let landedToken = lift.flatMap { $0.isHeld ? nil : $0.token }
            let maxPixel = renderMaxPixel
            if let lastRender, lastRender.document == input,
                lastRender.maxPixel == maxPixel || (draft != nil && Self.covers(lastRender.maxPixel, maxPixel))
            {
                // A drag that has not changed anything yet keeps the sharper picture it started on. A move of a lifted
                // mark changes nothing here either.
                showPreview(lifting: heldToken, landed: landedToken)
                break
            }
            let cache = renderCache
            // The crop view shows one screenshot of the edit. Pruning to it would drop the others' burned-in shots.
            let prunes = input.images.count == document.images.count
            let image = await Task.detached(priority: .userInitiated) {
                try? Renderer.render(input, maxPixel: maxPixel, cache: cache, prunesCache: prunes)
            }.value
            previewRenders += 1
            lastRender = (input, maxPixel)
            // A failed render keeps the last good preview. Export fails with its own error.
            if let image {
                preview = image
                previewDocument = input
                showPreview(lifting: heldToken, landed: landedToken)
            } else if !didTrackPreviewFailure {
                didTrackPreviewFailure = true
                analytics.track(.previewFailed())
            }
        }
        renderTask = nil
    }

    /// Records, in the turn a preview shows, which lift's mark it lacks, and lets go of a landed lift whose mark it has.
    private func showPreview(lifting heldToken: Int?, landed landedToken: Int?) {
        if previewLiftToken != heldToken { previewLiftToken = heldToken }
        guard let landedToken, let landed = lift, landed.token == landedToken, !landed.isHeld else { return }
        lift = nil
        liftLayer = nil
    }

    // MARK: Lifted marks

    /// Holds `mark` off the preview for the drag that just began.
    private func liftMark(_ mark: Selection) {
        liftCount += 1
        lift = Lift(token: liftCount, mark: mark, imageID: document.activeImageID)
        liftLayer = nil
        scheduleRender()
        scheduleLayerRender()
    }

    /// Ends the hold of the lift `token`, or of the current one: the preview renders once with the mark. A text box
    /// that waits for its words lands only when its token is given.
    private func landLift(_ token: Int? = nil) {
        guard var landing = lift, landing.isHeld else { return }
        if let token {
            guard token == landing.token else { return }
        } else if landing.landsAfterPlacement {
            return
        }
        landing.isHeld = false
        lift = landing
        scheduleRender()
    }

    /// Keeps the lift of box `id` held past the end of its drag, until its words are found again. Returns its token.
    private func holdLiftForPlacement(of id: UUID) -> Int? {
        guard var held = lift, held.isHeld, held.mark == .redaction(id) else { return nil }
        held.landsAfterPlacement = true
        lift = held
        return held.token
    }

    /// The lifted line, arrow or note as the document has it now. Nil for a box, and for a mark that is gone.
    func liftedMark(_ lift: Lift) -> LiftedMark? {
        guard let image = document.images.first(where: { $0.id == lift.imageID }) else { return nil }
        switch lift.mark {
        case .stroke(let id): return image.strokes.first { $0.id == id }.map(LiftedMark.stroke)
        case .arrow(let id): return image.arrows.first { $0.id == id }.map(LiftedMark.arrow)
        case .text(let id): return image.texts.first { $0.id == id }.map(LiftedMark.note)
        case .redaction: return nil
        }
    }

    /// Latest wins, as `scheduleRender`. The lifted mark is drawn alone again only when it changed by more than a
    /// move: the canvas shifts the layer it has for a move.
    private func scheduleLayerRender() {
        guard layerTask == nil else { return }
        layerTask = Task { [weak self] in await self?.layerLoop() }
    }

    private func layerLoop() async {
        while let lift = self.lift, let mark = liftedMark(lift) {
            if let shown = liftLayer, shown.mark == mark || shown.mark.isMoved(to: mark) { break }
            let doc = document
            let maxPixel = renderMaxPixel
            let imageID = lift.imageID
            let layer = await Task.detached(priority: .userInitiated) {
                try? MarkLayer.render(mark, of: imageID, in: doc, maxPixel: maxPixel)
            }.value
            layerRenders += 1
            // A newer lift draws its own mark next.
            guard self.lift?.token == lift.token else { continue }
            liftLayer = layer
            if layer == nil { break }
        }
        layerTask = nil
    }

    /// Waits until no preview or layer render runs or waits to run. For tests.
    func renderIdle() async {
        while let task = renderTask ?? layerTask { await task.value }
    }

    /// `previewMaxPixel`, held to `previewGestureMaxPixel` while a draft is open. Nil is no limit.
    private var renderMaxPixel: Int? {
        guard draft != nil, let cap = previewGestureMaxPixel else { return previewMaxPixel }
        return previewMaxPixel.map { min($0, cap) } ?? cap
    }

    /// Whether a render at `rendered` has at least the detail of one at `wanted`. Nil is full size.
    private static func covers(_ rendered: Int?, _ wanted: Int?) -> Bool {
        guard let rendered else { return true }
        guard let wanted else { return false }
        return rendered >= wanted
    }
}
