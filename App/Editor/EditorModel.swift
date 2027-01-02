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
        case .backdrop:
            "Pick a color, photo, or wallpaper, then drag the shot to place it. Hold the picture for a menu."
        case .crop: "Drag the corners to trim. Rotate turns the picture."
        case .redact: "Tap a word or drag a box over anything you want to hide. Hold the picture for a menu."
        case .draw: "Draw with a pen or a marker. The eraser takes away a line or an arrow it touches. Hold for a menu."
        case .arrow: "Drag to draw an arrow. Drag its ends to aim it and its middle to bend it. Hold for a menu."
        case .text:
            "Tap the image to add words. Drag to move them, and drag the corner to size and turn them. Hold for a menu."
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

    var strokeKind: StrokeKind? {
        switch self {
        case .pen: .pen
        case .marker: .marker
        case .eraser: nil
        }
    }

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
    case imageFailed

    init(_ error: Error) {
        self = error is RedactorError ? .redactionFailed : .imageFailed
    }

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
    private var draft: ShotDocument? {
        didSet {
            scheduleRender()
            if lift != nil { scheduleLayerRender() }
        }
    }
    /// Whether a drag is under way, between `beginGesture` and `endGesture`.
    var isGesturing: Bool { draft != nil }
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
    var showsDock = false
    /// The screenshots tray is up: the list, another one, and how they sit. A tap on a screenshot of several opens it.
    private(set) var showsScreenshots = false
    private(set) var wordsHiddenByTap = 0
    private(set) var wordFade: WordFade?
    private(set) var holdMenu: HoldMenu?
    private(set) var preview: CGImage?
    /// The document `preview` was rendered from (while cropping, the active screenshot alone and whole). The canvas
    /// lays the ring, the boxes and the handles out from it, so they stay on the picture on screen while a newer
    /// render is in flight.
    private(set) var previewDocument: ShotDocument?
    /// The hold `preview` was rendered with, so the rings use the same canvas as the picture on screen.
    private(set) var previewHold: CompositionHold?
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
    private(set) var liftLayer: MarkLayer?
    /// The marks drawn over the lifted one in its screenshot, each on its own layer, drawn once for the lift with
    /// `token`. The preview leaves them out too and the canvas shows them over the lifted layer, so a lifted mark keeps
    /// its place in the order (`ShotImage.marks`).
    private(set) var liftCover: (token: Int, layers: [MarkLayer])?
    private(set) var previewLiftToken: Int?
    /// The lift the canvas draws: only while the preview on screen lacks its mark. At the start of a drag it waits for
    /// the first render without the mark, so the mark never shows twice.
    var shownLift: Lift? {
        guard let lift, lift.token == previewLiftToken else { return nil }
        return lift
    }
    private(set) var recentID: UUID?
    private(set) var redactStyle: RedactStyle
    private(set) var redactScope: RedactScope
    private(set) var redactTint: RedactTint
    private(set) var redactStrength: Double
    /// What is picked on the image. One thing at a time, so one bar shows: picking a box lets go of an arrow, and
    /// picking an arrow lets go of a box.
    enum Selection: Equatable {
        case redaction(UUID)
        case arrow(UUID)
        case text(UUID)
        case stroke(UUID)

        var tool: EditorTool {
            switch self {
            case .redaction: .redact
            case .arrow: .arrow
            case .stroke: .draw
            case .text: .text
            }
        }

        var id: UUID {
            switch self {
            case .redaction(let id), .arrow(let id), .text(let id), .stroke(let id): id
            }
        }
    }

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

    private(set) var textStyle: TextStyle
    private(set) var textFont: TextFont
    private(set) var textAlign: TextAlign
    private(set) var textTint: RedactTint
    private(set) var textSize: Double
    private(set) var editingTextID: UUID?
    var isEditingText: Bool { editingTextID != nil }
    private(set) var arrowStyle: ArrowStyle
    private(set) var arrowTint: RedactTint
    private(set) var arrowWidth: Double
    private(set) var arrowEdge: RedactTint?
    private(set) var drawMode: DrawMode
    private(set) var strokeTints: [StrokeKind: RedactTint]
    private(set) var strokeWidths: [StrokeKind: Double]
    private(set) var pendingSelection: PixelRect?
    private(set) var recognized: RecognizedCopy?
    @ObservationIgnored var recognizedLifetime: Duration = .seconds(6)
    @ObservationIgnored private var recognizedExpiry: Task<Void, Never>?
    private(set) var notice: EditorNotice?
    private(set) var isScanning = false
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
    /// Screenshots a words pass has started for. The pass may find nothing. In memory only, and not a view update.
    @ObservationIgnored private(set) var askedForWords: Set<UUID> = []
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
    @ObservationIgnored private var lastRender: (document: ShotDocument, maxPixel: Int?, hold: CompositionHold?)?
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
    @ObservationIgnored private let openedAt = ContinuousClock.now
    @ObservationIgnored private var exportCount = 0
    @ObservationIgnored private var didTrackClose = false
    @ObservationIgnored private var didTrackPreviewFailure = false
    /// The document as Recent last got it, so keeping an unchanged edit again writes nothing.
    @ObservationIgnored private var keptDocument: ShotDocument?
    /// The save to Recent in flight. The next one waits for it.
    @ObservationIgnored private var saving: Task<Bool, Never>?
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

    convenience init(
        sources: [SourceImage], defaults: UserDefaults = SharedContainer.defaults, previewMaxPixel: Int? = 1600,
        recents: RecentStore = .shared, analytics: Analytics = .shared
    ) {
        let images = sources.prefix(ShotDocument.maxImages).map { ShotImage(source: $0) }
        self.init(
            history: History(ShotDocument(images: images, backdrop: Self.newShotBackdrop(in: defaults))),
            recentID: nil, defaults: defaults, previewMaxPixel: previewMaxPixel, recents: recents, analytics: analytics)
    }

    /// Reopens a Recent edit as it was left, then centers it. Issue #57: the padding stays equal unless the user
    /// resized a screenshot, which keeps the place they put it.
    convenience init(
        document: ShotDocument, recentID: UUID, defaults: UserDefaults = SharedContainer.defaults,
        previewMaxPixel: Int? = 1600, recents: RecentStore = .shared, analytics: Analytics = .shared
    ) {
        var opened = document
        if opened.images.allSatisfy({ $0.scale == 1 }) {
            opened.backdrop?.offsetX = 0
            opened.backdrop?.offsetY = 0
        }
        self.init(
            history: History(opened), recentID: recentID, defaults: defaults, previewMaxPixel: previewMaxPixel,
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
    var isSelecting: Bool { panel == .redact || panel == .draw || panel == .arrow || panel == .text }
    var drawsOnImage: Bool { panel == nil || isSelecting }
    /// A box or an arrow is being moved or reshaped. Its bar hides until the drag ends. The bar's own slider also
    /// edits in a draft, so an open draft is not enough to tell: a slider that hid its bar could not be dragged.
    private(set) var isReshaping = false
    /// The arrow a drag is drawing, so its end counts it as added once, and a move or a bend never does.
    private var drawingArrowID: UUID?
    var isCropped: Bool { document.activeImage.crop != PixelRect(document.activeImage.orientedSize) }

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

    /// A change Shott makes when Vision answers, which can be in the middle of a drag or of typing. It is its own undo
    /// step there too, so undoing the drag never takes the boxes with it.
    private func applyOwnStep(_ change: (inout ShotDocument) -> Void) {
        history.apply(change)
        if draft != nil { change(&draft!) }
    }

    func beginGesture() {
        cancelPendingCommit()
        if draft == nil { draft = history.current }
    }

    func endGesture() {
        cancelPendingCommit()
        if isReshaping { isReshaping = false }
        landLift()
        compositionHold = nil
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

    var imageRoom: Int { ShotDocument.maxImages - document.images.count }

    func addImages(_ sources: [SourceImage]) async {
        let added = sources.prefix(imageRoom).map { ShotImage(source: $0) }
        guard !added.isEmpty else { return }
        endGesture()
        selection = nil
        apply { doc in
            for image in added { doc.insert(image) }
        }
        await scanJoined(added.map(\.id))
    }

    /// Puts another picture in the place of a screenshot. Its boxes, marks and crop belonged to the old picture, so
    /// the new one starts bare.
    func replaceImage(_ id: UUID, with source: SourceImage) async {
        var image = ShotImage(source: source)
        if let old = document.images.first(where: { $0.id == id }) {
            image.offset = old.offset
            image.scale = old.scale
            image.rotation = old.rotation
        }
        endGesture()
        selection = nil
        apply { $0.replace(id, with: image) }
        await scanJoined([image.id])
    }

    func duplicateImage(_ id: UUID) async {
        guard document.canAddImage, let index = document.images.firstIndex(where: { $0.id == id }) else { return }
        endGesture()
        selection = nil
        let copy = document.images[index].duplicated()
        apply { $0.insert(copy, at: index + 1) }
        await scanJoined([copy.id])
    }

    /// A screenshot that joined after open gets the same look a new edit does: private details when that is on, then
    /// the words pass for any of these that still has none. Low memory skips both, since each is a Vision pass. The
    /// words are what a tap hides, and they are not copied from another screenshot.
    private func scanJoined(_ imageIDs: [UUID]) async {
        let ids = imageIDs.filter { id in document.images.contains { $0.id == id } }
        guard !ids.isEmpty else { return }
        if Self.shouldAutoHide(in: defaults) { await hidePrivateDetails(inEach: ids) }
        if !Self.isMemoryLow { await readWords(in: ids) }
    }

    func removeImage(_ id: UUID) {
        guard document.images.count > 1 else { return }
        endGesture()
        selection = nil
        apply { $0.remove(id) }
    }

    func moveImage(_ id: UUID, to index: Int) {
        endGesture()
        apply { $0.move(id, to: index) }
    }

    static let gestureHint = "Tap a word or drag to hide. Hold for a menu. Tools has more."

    /// The screenshot whose ring and handles a tap outside let go. Another screenshot's, or none, shows them.
    private var unfocusedImageID: UUID?

    /// Whether the active screenshot shows its ring and handles. A tap outside every screenshot lets them go, and a
    /// tap on one takes them again. No tool depends on it.
    var isImageFocused: Bool { unfocusedImageID != document.activeImageID }

    /// A hold on the picture of several asked for its handles while a tool stayed open (TestFlight #69). A tap on the
    /// backdrop lets them go.
    var handlesWhileTool = false

    /// Lets go of the active screenshot's ring and handles, without changing which one the tools act on.
    func unfocusImage() {
        unfocusedImageID = document.activeImageID
        handlesWhileTool = false
    }

    /// Shows the active screenshot's ring and handles again.
    func focusImage() {
        unfocusedImageID = nil
    }

    /// Makes another screenshot the one the tools act on. What was picked belongs to the screenshot before, so it is
    /// let go.
    func activateImage(_ id: UUID) {
        guard document.images.contains(where: { $0.id == id }) else { return }
        focusImage()
        guard id != document.activeImageID else { return }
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
        showsScreenshots = false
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

    func toggle(_ tool: EditorTool) {
        if panel == tool {
            panel = nil
        } else {
            open(tool)
        }
    }

    // MARK: Dock

    var trayTool: EditorTool? { panel ?? selection?.tool }

    var dockIsShown: Bool { showsDock || trayTool != nil }

    func toggleInDock(_ tool: EditorTool) {
        showsDock = true
        guard trayTool == tool else { return open(tool) }
        endGesture()
        panel = nil
        selection = nil
    }

    func closeTray() {
        endGesture()
        panel = nil
        selection = nil
    }

    func foldDock() {
        closeTray()
        holdMenu = nil
        lastTap = nil
        showsDock = false
        showsScreenshots = false
    }

    /// The list of screenshots, a way to add one, and the layout. It takes the tray while no tool is open.
    /// A picked box or mark would keep its own tray, so it is let go.
    func openScreenshots() {
        guard document.images.count > 1, !isCropping else { return }
        endGesture()
        if panel != nil { panel = nil }
        selection = nil
        showsScreenshots = true
        showsDock = true
        holdMenu = nil
    }

    func toggleScreenshots() {
        if showsScreenshots, panel == nil {
            showsScreenshots = false
        } else {
            openScreenshots()
        }
    }

    /// Opens a tool's controls without adding a backdrop or a note. A tap on a mark uses this, so the next drag
    /// follows that tool.
    func focus(_ tool: EditorTool) {
        showsScreenshots = false
        guard panel != tool else { return }
        panel = tool
    }

    /// Lines the screenshots up and lets each keep its own size, so the choice shows. On a backdrop the whole group
    /// also moves that way: a row goes up or down, a column goes to the side.
    func setAlignment(_ align: Arrangement.Align) {
        let current = document.arrangement
        let share: Double =
            switch align {
            case .start: -1
            case .center: 0
            case .end: 1
            }
        let movesGroup = document.backdrop != nil && current.style != .grid
        let placed = document.backdrop.map { current.style == .column ? $0.offsetX : $0.offsetY }
        guard current.align != align || current.matchSizes || (movesGroup && placed != share) else { return }
        apply { document in
            document.arrangement.align = align
            document.arrangement.matchSizes = false
            guard document.backdrop != nil, document.arrangement.style != .grid else { return }
            if document.arrangement.style == .column {
                document.backdrop?.offsetX = share
            } else {
                document.backdrop?.offsetY = share
            }
        }
    }

    // MARK: Crop is a mode

    @ObservationIgnored private var cropStart: ShotDocument?

    func cancelCrop() {
        endGesture()
        if var start = cropStart {
            // A box that landed during Crop, from the look for private details or a box still being placed, is not
            // Crop's to take back. It stays, turned back with the picture.
            for image in document.images {
                start.updateImage(image.id) { old in
                    let known = Set(old.redactions.map(\.id))
                    old.redactions += Orientation.rotateCW(
                        image.redactions.filter { !known.contains($0.id) }, in: image.orientedSize,
                        quarters: old.quarters - image.quarters)
                }
            }
            if start != document { apply { $0 = start } }
        }
        cropStart = nil
        dropStaleCropAspect()
        panel = nil
        selection = nil
    }

    // MARK: A tap on the backdrop

    func isOnBackdrop(_ point: CGPoint) -> Bool {
        guard document.backdrop != nil else { return false }
        let composition = Layout.composition(for: document)
        guard let active = composition.placement(of: document.activeImageID) else { return false }
        return composition.placement(at: active.canvasPoint(of: point)) == nil
    }

    // MARK: Taps on the picture

    private enum TapEffect: Equatable {
        case dock
        case box(UUID)
        case word(UUID)
        case backdrop(wasShown: Bool)
    }

    private static let tapWindow: Duration = .milliseconds(450)

    func tapPicture(at point: CGPoint) {
        if let until = ignoresTapsUntil, ContinuousClock.now < until { return }
        if let box = document.activeImage.redactions.last(where: { $0.rect.cgRect.contains(point) }) {
            if let lastTap, ContinuousClock.now - lastTap.at < Self.tapWindow {
                switch lastTap.effect {
                case .dock:
                    // The dock's toggle moved the picture, so this second tap of a double tap can land
                    // on a box it put under the finger: toggle back instead of picking it.
                    self.lastTap = nil
                    showsDock.toggle()
                    return
                case .box:
                    // A double tap on a box zooms and lets go of it.
                    self.lastTap = nil
                    selection = nil
                    return
                default:
                    break
                }
            }
            // The second tap of a double tap lands on the box its first tap made, and the double tap still takes
            // that box back.
            if lastTap?.effect != .word(box.id) { lastTap = nil }
            selection = .redaction(box.id)
            lastTap = (.box(box.id), .now)
            return
        }
        // Several screenshots are full of words. A tap on one asks for their list, not a hidden word. Hide still
        // hides a word, and one screenshot still does.
        if document.images.count > 1, !isCropping, panel != .redact, !isOnBackdrop(point) {
            lastTap = nil
            openScreenshots()
            return
        }
        if let word = word(at: point) {
            // A double tap zooms: after its first tap toggled the dock, the picture moved, so this
            // second tap can land on a word it put under the finger. Toggle back, hide nothing.
            if let lastTap, lastTap.effect == .dock, ContinuousClock.now - lastTap.at < Self.tapWindow {
                self.lastTap = nil
                showsDock.toggle()
                return
            }
            let id = hide(word)
            lastTap = (.word(id), .now)
            return
        }
        lastTap = nil
        if selection != nil {
            selection = nil
            return
        }
        // A tap on a screenshot of several opens its list and layout. A tap on the backdrop keeps Backdrop.
        if document.images.count > 1, !isCropping, !isOnBackdrop(point) {
            openScreenshots()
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
    /// Backdrop closes with the dock as it was. The tap that came with the double tap adds nothing, whichever
    /// order the two handlers run in.
    func takeBackWordTap() {
        ignoresTapsUntil = .now + .milliseconds(150)
        guard let tap = lastTap else { return }
        switch tap.effect {
        case .dock, .box:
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

    func tappableWords(in imageID: UUID? = nil) -> [PixelRect] {
        let id = imageID ?? document.activeImageID
        guard let found = foundWords[id], let image = document.images.first(where: { $0.id == id }) else { return [] }
        let crop = Layout.effectiveCrop(image).cgRect
        return Orientation.rotateCW(found.boxes, in: found.size, quarters: image.quarters - found.quarters)
            .filter { word in
                crop.intersects(word.cgRect) && !image.redactions.contains { $0.hides(word) }
            }
    }

    var hasTappableWords: Bool { !tappableWords().isEmpty }

    private func word(at point: CGPoint) -> PixelRect? {
        guard panel == nil || panel == .redact else { return nil }
        guard Layout.effectiveCrop(document.activeImage).cgRect.contains(point) else { return nil }
        return tappableWords()
            .filter { $0.cgRect.insetBy(dx: -4, dy: -4).contains(point) }
            .min { $0.width * $0.height < $1.width * $1.height }
    }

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

    struct WordFade: Equatable {
        let id: UUID
        let rect: PixelRect
    }

    /// The small menu a hold on the picture opens at the finger (docs/design/one-thumb.md, section 4). What is
    /// picked from it lands where the finger held.
    struct HoldMenu: Equatable, Identifiable {
        enum Item: String, Identifiable {
            case bringToFront, sendToBack, bringImageToFront, sendImageToBack, arrow, text, pen, hideArea, crop,
                copyWords, resetImage

            var id: String { rawValue }

            var title: String {
                switch self {
                case .bringToFront: "Bring to front"
                case .sendToBack: "Send to back"
                case .bringImageToFront: "Bring to front"
                case .sendImageToBack: "Send to back"
                case .arrow: "Arrow"
                case .text: "Text"
                case .pen: "Pen"
                case .hideArea: "Hide area"
                case .crop: "Crop"
                case .copyWords: "Copy words"
                case .resetImage: "Reset"
                }
            }

            var symbol: String {
                switch self {
                case .bringToFront: "arrow.up.to.line"
                case .sendToBack: "arrow.down.to.line"
                case .bringImageToFront: "arrow.up.to.line"
                case .sendImageToBack: "arrow.down.to.line"
                case .arrow: EditorTool.arrow.symbol
                case .text: EditorTool.text.symbol
                case .pen: "pencil.tip"
                case .hideArea: EditorTool.redact.symbol
                case .crop: EditorTool.crop.symbol
                case .copyWords: "doc.on.doc"
                case .resetImage: "arrow.counterclockwise"
                }
            }
        }

        let id = UUID()
        let canvasPoint: CGPoint
        /// The same spot in the turned frame of the screenshot that was active when the menu opened.
        let point: CGPoint
        /// The line, arrow or note of that screenshot drawn on top at the spot, which Bring to front and Send to back
        /// move.
        let mark: UUID?
        /// The screenshot under the finger, which its own Bring to front and Send to back move when no mark is there.
        let image: UUID?
        let items: [Item]
    }

    /// A hold on the picture, at a canvas point, opens the menu there. Hide does this on its own; Backdrop, Draw,
    /// Arrow and Text do it from the canvas, so a tool being open does not block it. Crop does not. A hold on a line,
    /// an arrow or a note of the active screenshot, within `reach` image pixels, keeps it active, since a mark can lie
    /// over another screenshot. A hold over another screenshot of the edit makes that one active first. On a mark the
    /// menu offers Bring to front and Send to back, each only when it would change the order. Copy words is offered
    /// on a word the look found that no box hides, and anywhere on a screenshot no look has read yet, so the words can
    /// always be copied. Reset is offered on a screenshot of several moved, resized or turned by itself.
    func openHoldMenu(atCanvas canvasPoint: CGPoint, reach: Double = 0) {
        openHoldMenu(atCanvas: canvasPoint, reachOf: { _ in reach })
    }

    /// Opens the hold menu with the finger's reach in image pixels for each mark, from `lineReach` and `noteReach`.
    /// `pixelsPerPoint` is canvas pixels per screen point. It is divided by the active screenshot's `Placement.scale`
    /// as each mark is tested, so a hold that activates another screenshot uses that one's scale.
    func openHoldMenu(atCanvas canvasPoint: CGPoint, pixelsPerPoint: Double) {
        openHoldMenu(
            atCanvas: canvasPoint,
            reachOf: { mark in
                let scale = Layout.composition(for: document).placement(of: document.activeImageID)?.scale ?? 1
                return Self.imageReach(for: mark, pixelsPerPoint: pixelsPerPoint / max(scale, 0.0001))
            })
    }

    private func openHoldMenu(atCanvas canvasPoint: CGPoint, reachOf: (Mark) -> Double) {
        let composition = Layout.composition(for: document)
        var mark = topMark(atCanvas: canvasPoint, reachOf: reachOf, in: composition)
        if mark == nil {
            guard let target = Self.holdTarget(at: canvasPoint, in: composition, active: document.activeImageID)
            else { return }
            if target.imageID != document.activeImageID {
                activateImage(target.imageID)
                mark = topMark(atCanvas: canvasPoint, reachOf: reachOf, in: composition)
            }
        }
        guard let placement = composition.placement(of: document.activeImageID) else { return }
        let point = placement.imagePoint(of: canvasPoint)
        let heldImage = composition.placement(at: canvasPoint)?.imageID
        var items: [HoldMenu.Item] = []
        if let mark, document.activeImage.canBringToFront(mark) { items.append(.bringToFront) }
        if let mark, document.activeImage.canSendToBack(mark) { items.append(.sendToBack) }
        // A hold on the picture itself orders the screenshots; a hold on a mark orders the marks.
        if mark == nil, let heldImage {
            if document.canBringToFront(image: heldImage) { items.append(.bringImageToFront) }
            if document.canSendToBack(image: heldImage) { items.append(.sendImageToBack) }
        }
        items += [.arrow, .text, .pen, .hideArea, .crop]
        if holdsWord(at: point) { items.append(.copyWords) }
        if document.images.count > 1, document.activeImage.isAdjusted { items.append(.resetImage) }
        // The picture's own handles, even while a tool stays open. A hold on a mark orders that mark instead.
        if mark == nil, document.images.count > 1, heldImage != nil {
            handlesWhileTool = true
            focusImage()
        }
        holdMenu = HoldMenu(
            canvasPoint: canvasPoint, point: point, mark: mark, image: heldImage, items: items)
    }

    /// The line, arrow or note of the active screenshot drawn on top within its `reach` image pixels of a canvas point.
    private func topMark(
        atCanvas canvasPoint: CGPoint, reachOf: (Mark) -> Double, in composition: Composition
    ) -> UUID? {
        guard let placement = composition.placement(of: document.activeImageID) else { return nil }
        let point = PixelPoint(placement.imagePoint(of: canvasPoint))
        return document.activeImage.marks.last { touches($0, at: point, reach: reachOf($0)) }?.id
    }

    func closeHoldMenu() {
        holdMenu = nil
    }

    func chooseFromHoldMenu(_ item: HoldMenu.Item) async {
        guard let menu = holdMenu else { return }
        holdMenu = nil
        switch item {
        case .bringToFront:
            if let mark = menu.mark { bringToFront(mark) }
        case .sendToBack:
            if let mark = menu.mark { sendToBack(mark) }
        case .bringImageToFront:
            if let image = menu.image { bringImageToFront(image) }
        case .sendImageToBack:
            if let image = menu.image { sendImageToBack(image) }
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
        case .resetImage:
            resetImage(document.activeImageID)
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

    // MARK: The order of the marks

    /// Draws a line, an arrow or a note of the active screenshot over its other marks, as one undo step. Nothing
    /// changes when it is on top already.
    func bringToFront(_ id: UUID) {
        guard document.activeImage.canBringToFront(id) else { return }
        endGesture()
        apply { $0.activeImage.bringToFront(id) }
    }

    /// Draws a line, an arrow or a note of the active screenshot under its other marks, as one undo step.
    func sendToBack(_ id: UUID) {
        guard document.activeImage.canSendToBack(id) else { return }
        endGesture()
        apply { $0.activeImage.sendToBack(id) }
    }

    // MARK: The order of the screenshots

    /// Draws a screenshot over the others, as one undo step. Nothing changes when it is on top already.
    func bringImageToFront(_ id: UUID) {
        guard document.canBringToFront(image: id) else { return }
        endGesture()
        apply { $0.bringToFront(image: id) }
    }

    /// Draws a screenshot under the others, as one undo step.
    func sendImageToBack(_ id: UUID) {
        guard document.canSendToBack(image: id) else { return }
        endGesture()
        apply { $0.sendToBack(image: id) }
    }

    // MARK: Moving one screenshot

    /// What a drag on the picture moves: the backdrop's offsets, or one screenshot's offset with several.
    enum PictureMove: Equatable {
        case group(x: Double, y: Double)
        case image(UUID, from: ImageOffset)
    }

    /// The canvas a picture drag started on. Nil except between `beginPictureMove` and `endGesture`.
    private(set) var compositionHold: CompositionHold?

    /// What a drag from this canvas point moves, or nil when the picture has no backdrop to move in.
    func beginPictureMove(atCanvas point: CGPoint) -> PictureMove? {
        let layout = Layout.composition(for: document)
        guard let backdrop = document.backdrop else { return nil }
        compositionHold = CompositionHold(
            size: layout.size,
            offsets: Dictionary(uniqueKeysWithValues: document.images.map { ($0.id, $0.offset) }),
            backdropOffsetX: backdrop.offsetX, backdropOffsetY: backdrop.offsetY)
        if layout.placements.count > 1, let under = layout.placement(at: point),
            let image = document.images.first(where: { $0.id == under.imageID })
        {
            return .image(image.id, from: image.offset)
        }
        return .group(x: backdrop.offsetX, y: backdrop.offsetY)
    }

    /// Whether a drag at this canvas point starts on a mark of the active screenshot.
    func isMarkUnder(atCanvas point: CGPoint) -> Bool {
        topMark(atCanvas: point, reachOf: { _ in 0 }, in: Layout.composition(for: document)) != nil
    }

    /// Applies a drag from where `beginPictureMove` was, inside the canvas the drag started on. Letting go frames
    /// the picture again so the padding stays equal. The whole group stays centered, so a drag there does not
    /// leave one side of the backdrop thin, unless the user has resized a screenshot (issue #57).
    func movePicture(_ move: PictureMove, byCanvas translation: CGSize) {
        let layout = Layout.composition(for: document, holding: compositionHold)
        switch move {
        case .group(let startX, let startY):
            guard document.images.contains(where: { $0.scale != 1 }) else { return }
            let freeX = Double(layout.size.width) - layout.group.width
            let freeY = Double(layout.size.height) - layout.group.height
            let x = Layout.movedOffset(from: startX, by: Double(translation.width), free: freeX)
            let y = Layout.movedOffset(from: startY, by: Double(translation.height), free: freeY)
            apply {
                $0.backdrop?.offsetX = x
                $0.backdrop?.offsetY = y
            }
        case .image(let id, let from):
            let offset = ImageOffset(
                x: from.x + Double(translation.width) / Double(max(layout.size.width, 1)),
                y: from.y + Double(translation.height) / Double(max(layout.size.height, 1)))
            setImageOffset(offset, of: id)
        }
    }

    func setImageOffset(_ offset: ImageOffset, of id: UUID) {
        let held = Layout.heldOffset(offset, of: id, in: document)
        apply { $0.updateImage(id) { $0.offset = held } }
    }

    /// Resizes a screenshot of several about its card's center, as the canvas lets it have it (`Layout.heldScale`).
    func setImageScale(_ scale: Double, of id: UUID) {
        let held = Layout.heldScale(scale, of: id, in: document)
        apply { $0.updateImage(id) { $0.scale = held } }
    }

    /// Turns a screenshot of several about its card's center, snapped onto a quarter turn near one
    /// (`Layout.snappedRotation`).
    func setImageRotation(_ rotation: Double, of id: UUID) {
        let snapped = Layout.snappedRotation(rotation)
        apply { $0.updateImage(id) { $0.rotation = snapped } }
    }

    /// Puts every screenshot back where the arrangement puts it, at that size and angle, as one undo step.
    func resetImagePositions() {
        guard document.hasAdjustedImages else { return }
        endGesture()
        apply { $0.resetImageAdjustments() }
    }

    /// Puts one screenshot back where the arrangement puts it, at that size and angle, as one undo step.
    func resetImage(_ id: UUID) {
        guard document.images.first(where: { $0.id == id })?.isAdjusted == true else { return }
        endGesture()
        holdMenu = nil
        apply { $0.updateImage(id) { $0.resetAdjustments() } }
    }

    func rememberWords(_ boxes: [PixelRect], in imageID: UUID) {
        guard let image = document.images.first(where: { $0.id == imageID }) else { return }
        foundWords[imageID] = (boxes, image.orientedSize, image.quarters)
    }

    /// Reads the words of each screenshot that no look has read yet, and hides nothing. A reopened edit, or a new one
    /// with auto-hide off, gets its words for taps this way. One Vision pass a screenshot, one at a time.
    func readWords() async {
        await readWords(in: document.images.map(\.id))
    }

    /// Reads the words of these screenshots when no look has read them yet. A screenshot added, replaced or duplicated
    /// after open asks for its own pass, and nothing is copied from the one it came from.
    func readWords(in imageIDs: [UUID]) async {
        for id in imageIDs {
            guard foundWords[id] == nil, let shot = document.images.first(where: { $0.id == id }) else { continue }
            askedForWords.insert(id)
            let cache = renderCache
            let turned = await Task.detached(priority: .utility) { cache.orientedImage(of: shot) }.value
            guard let turned, let scan = try? await TextFinder.scan(in: turned) else { continue }
            if foundWords[shot.id] == nil { foundWords[shot.id] = (scan.words, shot.orientedSize, shot.quarters) }
        }
    }

    func chooseBackdropGradient(_ presetID: String) {
        chooseBackdrop(kind: "gradient") { _ in
            .gradient(presetID: presetID, style: .linear, swapped: false, angle: 0)
        }
    }

    /// A wallpaper keeps the blur the backdrop's picture already had.
    func chooseBackdropWallpaper(_ wallpaperID: String) {
        chooseBackdrop(kind: "wallpaper") { .wallpaper(wallpaperID: wallpaperID, blur: $0.imageBlur ?? 0) }
    }

    private func chooseBackdrop(kind: String, fill: (Fill) -> Fill) {
        endGesture()
        apply { document in
            var backdrop = document.backdrop ?? Self.lastBackdrop(in: defaults) ?? Backdrop()
            backdrop.fill = fill(backdrop.fill)
            document.backdrop = backdrop
        }
        analytics.track(.backdropChosen(kind: kind))
    }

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

    static func autoHides(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: SettingKey.autoHide) as? Bool ?? true
    }

    /// The share extension is ended by iOS at about 120 MB, and the look for private details reads the whole picture.
    /// Below this much free memory it is not started.
    static let lowMemoryBytes = 50 * 1_048_576

    /// Whether this much free memory, in an extension, is too low to scan the picture. Where iOS reports none (0), it
    /// is not low. The extension check is a parameter so a test can reach the true branch without being an extension.
    /// `availableBytes` is an `Int` because that is what `os_proc_available_memory()` returns in Swift.
    static func memoryIsLow(availableBytes: Int, inExtension: Bool) -> Bool {
        inExtension && availableBytes > 0 && availableBytes < lowMemoryBytes
    }

    /// True in the share extension when little memory is left.
    static var isMemoryLow: Bool {
        memoryIsLow(availableBytes: os_proc_available_memory(), inExtension: SharedContainer.isExtension)
    }

    static func shouldAutoHide(in defaults: UserDefaults) -> Bool {
        autoHides(in: defaults) && !isMemoryLow
    }

    func reportAutoHideSkipped() {
        notice = EditorNotice(
            message: "Low on memory, so private details were not hidden. Open Hide and tap Find private to hide them.")
    }

    static func copySavesToPhotos(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: SettingKey.copySaves)
    }

    static func copyKeepsEditing(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: SettingKey.copyStays)
    }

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

    /// The edit could not be written. The editor says so and stays, as Back does.
    func noteCouldNotKeep() {
        notice = EditorNotice(message: "Couldn't keep this edit. Tap back again to leave without it.")
    }

    /// Share asked to keep the edit and the write failed, so nothing is handed to the share sheet.
    func noteShareNotKept() {
        notice = EditorNotice(message: "Couldn't keep this edit, so nothing was shared.")
    }

    /// The share file could not be rendered. The Recent from the keep that already finished stays.
    func noteShareFailed(_ error: Error) {
        let cause = error as? ExportError ?? ExportError(error)
        analytics.track(.exportFailed(.share, reason: cause == .redactionFailed ? .redaction : .render))
        notice = EditorNotice(message: cause.message)
    }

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

    /// The PNG for Copy and Save to Photos, and the save to Recent that goes with it, which may still be running: the
    /// first save of an edit encodes each screenshot as a PNG of its own, and the export needs none of that. In the
    /// share extension the save comes first. iOS can end it during the full-size render, and the edit would be gone.
    func exportAndKeep() async throws -> (png: Data, keeping: Task<Bool, Never>) {
        endGesture()
        let keeping = Task { await saveToRecents() }
        if SharedContainer.isExtension { _ = await keeping.value }
        return (try await exportPNG(), keeping)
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

    static func isSparse(_ found: PixelRect, in drawn: PixelRect) -> Bool {
        Double(found.width) * Double(found.height) < sparseCoverage * Double(drawn.width) * Double(drawn.height)
    }

    private func warnIfSparse(_ found: PixelRect, in drawn: PixelRect) {
        guard Self.isSparse(found, in: drawn) else { return }
        notice = EditorNotice(message: "Hid only the words Shott found. Choose Area to hide the whole box.")
    }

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
            applyOwnStep { $0.updateImage(imageID) { $0.redactions.append(redaction) } }
            if document.activeImageID == imageID { selection = .redaction(redaction.id) }
            analytics.track(.redactionAdded(style: redaction.style, scope: RedactScope(target)))
        }
    }

    func addRedactionBox() async {
        let crop = Layout.effectiveCrop(document.activeImage)
        let width = max(crop.width * 3 / 5, 2 * SelectionGeometry.minimumSide)
        let height = max(min(crop.height / 8, width / 3), 2 * SelectionGeometry.minimumSide)
        let rect = PixelRect(
            x: crop.x + (crop.width - width) / 2, y: crop.y + (crop.height - height) / 2,
            width: min(width, crop.width), height: min(height, crop.height))
        await redact(offsetFromBoxes(rect, in: crop))
    }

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

    static let strengthSteps: [Double] = [0, 0.5, 1]

    static func nextStrength(after strength: Double) -> Double {
        strengthSteps.first { $0 > strength + 0.01 } ?? strengthSteps[0]
    }

    func chooseRedactStrength(_ strength: Double) {
        let clamped = Self.unitRange(strength)
        redactStrength = clamped
        defaults.set(clamped, forKey: SettingKey.redactStrength)
        guard let selected = selectedRedaction, selected.strength != clamped else { return }
        update(selected.id) { $0.strength = clamped }
    }

    func chooseRedactTint(_ tint: RedactTint) {
        redactTint = tint
        defaults.set(tint.storage, forKey: SettingKey.redactTint)
        guard let selected = selectedRedaction, selected.tint != tint else { return }
        update(selected.id) { $0.tint = tint }
    }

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

    func beginReshape() {
        beginGesture()
        isReshaping = selectedRedactionID != nil
        if let id = selectedRedactionID { liftMark(.redaction(id)) }
    }

    func reshapeSelectedRedaction(_ rect: PixelRect) {
        guard let id = selectedRedactionID else { return }
        let committed = history.current.images.first { $0.id == document.activeImageID }?.redactions
            .first { $0.id == id }
        apply { document in
            guard let index = document.activeImage.redactions.firstIndex(where: { $0.id == id }) else { return }
            var box = document.activeImage.redactions[index]
            box.rect = rect
            // A text box hides only the words found where it was. Until its new place is read it hides all of it, so a
            // Copy, Back or Undo that ends the drag early never shows what it was moved onto.
            if case .text = box.target {
                if let committed, committed.rect == rect {
                    box.target = committed.target
                    box.drawn = committed.drawn
                } else {
                    box.target = .text(boxes: [rect])
                    box.drawn = rect
                }
            }
            document.activeImage.redactions[index] = box
        }
    }

    /// Ends a move or resize as one undo step. A text box finds its words again in the new area, and covers the whole
    /// area when it finds none, so a word it hid before never shows again.
    func finishReshape() async {
        // Decided now, not when the placement runs: a Copy or Back in between ends the gesture and closes the draft.
        // A drag that ends where it began has its words already. Reading them again could drop one.
        guard let selected = selectedRedaction, case .text = selected.target, draft != nil,
            history.current.images.flatMap(\.redactions).first(where: { $0.id == selected.id }) != selected
        else {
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

    private static func drawnArea(_ area: PixelRect, for target: RedactTarget) -> PixelRect? {
        guard case .text = target else { return nil }
        return area
    }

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
        // A box counts only when a gesture cannot take it away: committed, the same on screen, and not under a finger.
        let held = isReshaping ? selectedRedactionID : nil
        let committed = history.current.images.first { $0.id == shot.id }?.redactions ?? []
        let existing = committed.filter { $0.id != held && now.redactions.contains($0) }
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
        applyOwnStep { $0.updateImage(shot.id) { $0.redactions.append(contentsOf: added) } }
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

    private func redaction(_ id: UUID, in imageID: UUID) -> Redaction? {
        document.images.first(where: { $0.id == imageID })?.redactions.first { $0.id == id }
    }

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

    var activeArrow: (style: ArrowStyle, tint: RedactTint, width: Double) {
        guard let arrow = selectedArrow else { return (arrowStyle, arrowTint, arrowWidth) }
        return (arrow.style, arrow.tint, arrow.width)
    }

    var activeArrowEdge: RedactTint? {
        guard let arrow = selectedArrow else { return arrowEdge }
        return arrow.edge
    }

    func selectArrow(_ id: UUID?) {
        if let id {
            selection = .arrow(id)
        } else if selectedArrowID != nil {
            selection = nil
        }
    }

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

    @discardableResult
    func beginArrowReshape(_ id: UUID) -> Arrow? {
        guard let arrow = document.activeImage.arrows.first(where: { $0.id == id }) else { return nil }
        beginGesture()
        selection = .arrow(id)
        isReshaping = true
        liftMark(.arrow(id))
        return arrow
    }

    func setArrow(_ arrow: Arrow) {
        updateArrow(arrow.id) { $0 = arrow }
    }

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

    func chooseArrowStyle(_ style: ArrowStyle) {
        arrowStyle = style
        defaults.set(style.rawValue, forKey: SettingKey.arrowStyle)
        guard let selected = selectedArrow, selected.style != style else { return }
        updateArrow(selected.id) { $0.style = style }
    }

    func chooseArrowTint(_ tint: RedactTint) {
        arrowTint = tint
        defaults.set(tint.storage, forKey: SettingKey.arrowTint)
        guard let selected = selectedArrow, selected.tint != tint else { return }
        updateArrow(selected.id) { $0.tint = tint }
    }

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

    var activeStroke: (kind: StrokeKind, tint: RedactTint, width: Double) {
        if let stroke = selectedStroke { return (stroke.kind, stroke.tint, stroke.width) }
        let kind = drawMode.strokeKind ?? .pen
        return (kind, strokeTints[kind] ?? .coral, strokeWidths[kind] ?? Stroke.defaultWidth)
    }

    private var shortSide: Double {
        let size = document.activeImage.orientedSize
        return Double(min(size.width, size.height))
    }

    func chooseDrawMode(_ mode: DrawMode) {
        selection = nil
        rememberDrawMode(mode)
    }

    private func rememberDrawMode(_ mode: DrawMode) {
        drawMode = mode
        defaults.set(mode.rawValue, forKey: SettingKey.drawMode)
    }

    func addStroke(_ points: [PixelPoint]) {
        guard let kind = drawMode.strokeKind, !points.isEmpty else { return }
        let stroke = Stroke(
            kind: kind, points: StrokeGeometry.simplified(points), width: strokeWidths[kind] ?? Stroke.defaultWidth,
            tint: strokeTints[kind] ?? .coral)
        selection = nil
        apply { $0.activeImage.strokes.append(stroke) }
        analytics.track(.markAdded(MarkKind(kind), place: place(of: points[0])))
    }

    func selectStroke(_ id: UUID?) {
        guard let id else {
            if selectedStrokeID != nil { selection = nil }
            return
        }
        guard let stroke = document.activeImage.strokes.first(where: { $0.id == id }) else { return }
        selection = .stroke(id)
        rememberDrawMode(DrawMode(stroke.kind))
    }

    func tapInDraw(at point: PixelPoint, reach: Double) {
        if drawMode == .eraser {
            beginErasing()
            erase(at: point, reach: reach)
            endGesture()
            return
        }
        // Notes take no touch in Draw, so a line or an arrow under one is still picked.
        let linesAndArrows = document.activeImage.marks.filter {
            if case .note = $0 { return false }
            return true
        }
        switch topMark(of: linesAndArrows, at: point, reach: { _ in reach }) {
        case .stroke(let stroke)?:
            selectStroke(stroke.id)
        case .arrow(let arrow)?:
            // The panel first: it lets go of a pick that is not its tool's.
            panel = .arrow
            selection = .arrow(arrow.id)
        case .note?, nil:
            if selection != nil {
                selection = nil
            } else {
                addStroke([point])
            }
        }
    }

    func beginErasing() {
        beginGesture()
        selection = nil
    }

    func erase(at point: PixelPoint, reach: Double) {
        let strokes = Set(
            document.activeImage.strokes.filter {
                MarkHit.touches($0, at: point, reach: reach, shortSide: shortSide)
            }
            .map(\.id))
        let arrows = Set(
            document.activeImage.arrows.filter {
                MarkHit.touches($0, at: point, reach: reach, shortSide: shortSide)
            }.map(\.id))
        guard !strokes.isEmpty || !arrows.isEmpty else { return }
        apply { document in
            document.activeImage.strokes.removeAll { strokes.contains($0.id) }
            document.activeImage.arrows.removeAll { arrows.contains($0.id) }
        }
    }

    @discardableResult
    func beginStrokeMove(_ id: UUID) -> Stroke? {
        guard let stroke = document.activeImage.strokes.first(where: { $0.id == id }) else { return nil }
        beginGesture()
        selection = .stroke(id)
        isReshaping = true
        liftMark(.stroke(id))
        return stroke
    }

    func setStroke(_ stroke: Stroke) {
        updateStroke(stroke.id) { $0 = stroke }
    }

    func chooseStrokeTint(_ tint: RedactTint) {
        let kind = activeStroke.kind
        strokeTints[kind] = tint
        defaults.set(tint.storage, forKey: SettingKey.strokeTint(kind))
        guard let selected = selectedStroke, selected.tint != tint else { return }
        updateStroke(selected.id) { $0.tint = tint }
    }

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

    var activeText: (style: TextStyle, font: TextFont, align: TextAlign, tint: RedactTint, size: Double) {
        guard let note = selectedText else { return (textStyle, textFont, textAlign, textTint, textSize) }
        return (note.style, note.font, note.align, note.tint, note.size)
    }

    func selectText(_ id: UUID?) {
        if let id {
            selection = .text(id)
        } else if selectedTextID != nil {
            selection = nil
        }
    }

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

    func setTextString(_ string: String) {
        guard let id = editingTextID else { return }
        updateText(id) { $0.string = string }
    }

    func finishEditingText() {
        guard isEditingText else { return }
        endGesture()
    }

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
    /// so text a box hides never reaches the clipboard. The editor copies the result. QR codes are looked for in
    /// `codes` instead when it is given.
    func recognize(_ rect: PixelRect, codes: PixelRect? = nil) async {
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
        func inCrop(_ rect: PixelRect) -> PixelRect? {
            let local = CGRect(x: rect.x - crop.x, y: rect.y - crop.y, width: rect.width, height: rect.height)
                .intersection(CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
            guard !local.isNull, local.width >= 1, local.height >= 1 else { return nil }
            return PixelRect(
                x: Int(local.minX), y: Int(local.minY), width: Int(local.width), height: Int(local.height))
        }
        if let visible, let text = inCrop(rect) {
            items = try? await TextFinder.recognize(in: visible, rect: text, codes: codes.flatMap(inCrop))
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

    func onCanvas(_ point: CGPoint) -> CGPoint {
        let bounds = canvasBounds
        return CGPoint(
            x: min(max(point.x, bounds.minX), bounds.maxX), y: min(max(point.y, bounds.minY), bounds.maxY))
    }

    private func place(of point: PixelPoint) -> MarkPlace {
        Layout.effectiveCrop(document.activeImage).cgRect.contains(point.cgPoint) ? .image : .backdrop
    }

    /// Whether a line, an arrow or a note of the active screenshot is within its finger reach of a canvas point. A
    /// mark can lie over another screenshot, and a touch on it keeps its own screenshot active.
    func activeMarkTouches(canvasPoint: CGPoint, pixelsPerPoint: Double) -> Bool {
        guard let placement = Layout.composition(for: document).placement(of: document.activeImageID) else {
            return false
        }
        let point = PixelPoint(placement.imagePoint(of: canvasPoint))
        return document.activeImage.marks.contains { mark in
            touches(mark, at: point, reach: Self.imageReach(for: mark, pixelsPerPoint: pixelsPerPoint))
        }
    }

    private func touches(_ mark: Mark, at point: PixelPoint, reach: Double) -> Bool {
        MarkHit.touches(mark, at: point, reach: reach, shortSide: shortSide)
    }

    /// The mark of `marks`, bottom to top as `ShotImage.marks`, drawn on top at `point`. Each reaches `reach(mark)`
    /// image pixels past its edge.
    private func topMark(
        of marks: some BidirectionalCollection<Mark>, at point: PixelPoint, reach: (Mark) -> Double
    ) -> Mark? {
        marks.last { touches($0, at: point, reach: reach($0)) }
    }

    // MARK: Touches on the marks

    /// How far past a line or an arrow a finger still touches it, in points on screen. Their touch areas reach as far.
    nonisolated static let lineReach: CGFloat = 14
    /// How far past a note's box a finger still touches it, in points on screen.
    nonisolated static let noteReach: CGFloat = 10

    /// The finger's reach for a mark in image pixels: `lineReach` for a line or arrow, `noteReach` for a note.
    nonisolated static func imageReach(for mark: Mark, pixelsPerPoint: Double) -> Double {
        let points: CGFloat
        switch mark {
        case .stroke, .arrow: points = lineReach
        case .note: points = noteReach
        }
        return Double(points) * pixelsPerPoint
    }

    /// The line, arrow or note of the active screenshot a touch at `point` of its turned frame lands on: the one drawn
    /// on top there (`ShotImage.marks`), whatever its kind, so an arrow brought to the front over a note takes the
    /// touch. `touched` is the mark whose touch area took it: a mark drawn over it that reaches the point takes the
    /// touch from it, and with none it keeps it, since its area can reach a little past the test here (an arrow's
    /// head). `pixelsPerPoint` turns `lineReach` and `noteReach` into image pixels.
    func markTouched(at point: PixelPoint, pixelsPerPoint: Double, touched: UUID) -> Mark? {
        let fromTouched = document.activeImage.marks.drop { $0.id != touched }
        guard let own = fromTouched.first else { return nil }
        let top = topMark(of: fromTouched, at: point) { mark in
            Self.imageReach(for: mark, pixelsPerPoint: pixelsPerPoint)
        }
        return top ?? own
    }

    /// A tap on a line, an arrow or a note picks it. A tap on the picked note starts typing in it.
    func tapMark(_ id: UUID) {
        switch document.activeImage.marks.first(where: { $0.id == id }) {
        case .stroke?:
            selectStroke(id)
            focus(.draw)
        case .arrow?:
            selectArrow(id)
            focus(.arrow)
        case .note?:
            if editingTextID == id { return }
            if selectedTextID == id {
                editText(id)
            } else {
                selectText(id)
                focus(.text)
            }
        case nil:
            break
        }
    }

    /// Starts moving a line, an arrow or a note of the active screenshot, as a drag on it does. Nil when it is not
    /// there.
    func beginMarkMove(_ id: UUID) -> Mark? {
        switch document.activeImage.marks.first(where: { $0.id == id }) {
        case .stroke?: beginStrokeMove(id).map(Mark.stroke)
        case .arrow?: beginArrowReshape(id).map(Mark.arrow)
        case .note?: beginTextReshape(id).map(Mark.note)
        case nil: nil
        }
    }

    /// Moves the mark a drag started with by `moved` image pixels from where it was then.
    func moveMark(_ origin: Mark, by moved: CGSize) {
        switch origin {
        case .stroke(let stroke): setStroke(stroke.moved(by: moved))
        case .arrow(let arrow): setArrow(movedOnCanvas(arrow, by: moved))
        case .note(let note): setText(movedOnCanvas(note, by: moved))
        }
    }

    /// Ends a move of a mark as one undo step.
    func finishMarkMove(_ mark: Mark) {
        switch mark {
        case .stroke: endGesture()
        case .arrow: finishArrowGesture()
        case .note: finishTextGesture()
        }
    }

    /// The arrow moved by `moved` image pixels, as far as keeps both its ends on the canvas. An arrow the canvas
    /// already cuts moves freely.
    func movedOnCanvas(_ arrow: Arrow, by moved: CGSize) -> Arrow {
        let bounds = canvasBounds
        func fit(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            low > high ? value : min(max(value, low), high)
        }
        let xs = [CGFloat(arrow.start.x), CGFloat(arrow.end.x)]
        let ys = [CGFloat(arrow.start.y), CGFloat(arrow.end.y)]
        let limited = CGSize(
            width: fit(moved.width, bounds.minX - min(xs[0], xs[1]), bounds.maxX - max(xs[0], xs[1])),
            height: fit(moved.height, bounds.minY - min(ys[0], ys[1]), bounds.maxY - max(ys[0], ys[1])))
        return arrow.moved(by: limited)
    }

    /// The note moved by `moved` image pixels, its center kept on the canvas.
    func movedOnCanvas(_ note: TextNote, by moved: CGSize) -> TextNote {
        var next = note
        next.center = PixelPoint(onCanvas(CGPoint(x: note.center.x + moved.width, y: note.center.y + moved.height)))
        return next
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

    /// What Copy words reads for a hold at `point`, in the turned frame. The part around the finger is a third of the
    /// crop wide and a sixth tall. On its own it cuts lines off at its sides, so `text` is the whole lines of the
    /// paragraph held: the line of the word nearest the finger, then each line that reaches into that part, with no
    /// gap a copy would show as a blank line. With no words known, `text` is the part itself. `codes` always is:
    /// Vision finds the words around a QR code, not the code.
    static func copyArea(
        around point: CGPoint, words: [PixelRect], crop: PixelRect
    ) -> (text: PixelRect, codes: PixelRect) {
        let width = max(min(crop.width / 3, crop.width), 1)
        let height = max(min(crop.height / 6, crop.height), 1)
        let part = PixelRect(
            x: min(max(Int(point.x.rounded()) - width / 2, crop.x), crop.x + crop.width - width),
            y: min(max(Int(point.y.rounded()) - height / 2, crop.y), crop.y + crop.height - height),
            width: width, height: height)
        func distance(to word: PixelRect) -> CGFloat {
            let rect = word.cgRect
            return hypot(
                max(rect.minX - point.x, point.x - rect.maxX, 0), max(rect.minY - point.y, point.y - rect.maxY, 0))
        }
        var rest = words.filter { crop.cgRect.intersects($0.cgRect) }
        guard let nearest = rest.min(by: { distance(to: $0) < distance(to: $1) }) else { return (part, part) }

        var top = nearest.y, bottom = nearest.y + nearest.height
        var lines = nearest.cgRect
        func joins(_ word: PixelRect) -> Bool {
            let gap = max(top - (word.y + word.height), word.y - bottom)
            // On one line: they share half the height of the shorter.
            if -gap * 2 >= min(word.height, bottom - top) { return true }
            return word.y < part.y + part.height && part.y < word.y + word.height
                && !TextFinder.isParagraphGap(CGFloat(gap), CGFloat(nearest.height), CGFloat(word.height))
        }
        while let index = rest.firstIndex(where: joins) {
            let word = rest.remove(at: index)
            top = min(top, word.y)
            bottom = max(bottom, word.y + word.height)
            lines = lines.union(word.cgRect)
        }
        // Word boxes hug the letters, and Vision reads a line badly when its letters touch the edge.
        let margin = CGFloat(max(4, nearest.height / 4))
        let text = lines.insetBy(dx: -margin, dy: -margin).intersection(crop.cgRect)
        return (
            PixelRect(x: Int(text.minX), y: Int(text.minY), width: Int(text.width), height: Int(text.height)), part
        )
    }

    func copyText(atCanvas canvasPoint: CGPoint) async {
        guard
            let target = Self.holdTarget(
                at: canvasPoint, in: Layout.composition(for: document), active: document.activeImageID)
        else { return }
        if target.imageID != document.activeImageID { activateImage(target.imageID) }
        let point = target.point
        let image = document.activeImage
        let crop = Layout.effectiveCrop(image)
        // Words a box hides count too, so a line keeps its length. The boxes are burned in before the text is read.
        let words = foundWords[image.id].map {
            Orientation.rotateCW($0.boxes, in: $0.size, quarters: image.quarters - $0.quarters)
        }
        let area = Self.copyArea(around: point, words: words ?? [], crop: crop)
        await recognize(area.text, codes: area.codes)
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
    /// screenshot leaves nothing behind. An edit saved once is saved again even with nothing left to undo: Recent may
    /// hold a later step, such as one without a box that Undo has since brought back.
    /// A color still settling, or a drag still open, is committed first, so it counts.
    /// A look for private details, or a box still being placed, counts as a change once it lands: Back from the share
    /// extension or the shortcut used to return before that and keep nothing. False when the edit could not be written.
    @discardableResult
    func keepEdits() async -> Bool {
        finishEditingText()
        // A draft is not a step until the gesture ends. Committing it here does not touch a scan that is still running.
        endGesture()
        guard canUndo || saving != nil || isPlacing || hasPendingScans else { return true }
        if !canUndo { await settle() }
        guard canUndo || saving != nil else { return true }
        return await saveToRecents()
    }

    /// Keeps the edit when the app goes to the background, and asks iOS to wait for it. A process is suspended
    /// seconds after it leaves the screen, and a save cut short there leaves a Recent with no document.
    func keepEditsBeforeSuspension() {
        finishEditingText()
        endGesture()
        guard canUndo || saving != nil || isPlacing || hasPendingScans else { return }
        let save = Task { await keepEdits() }
        // Sendable, so the block carries no main-actor isolation: iOS calls it on a background queue.
        let wait: @Sendable (Bool) -> Void = { expired in
            // The time is up. Stop waiting. A write that already finished stays; cancelling does not delete its folder.
            guard !expired else {
                save.cancel()
                return
            }
            let done = DispatchSemaphore(value: 0)
            Task {
                _ = await save.value
                done.signal()
            }
            done.wait()
        }
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Keep the edit in Recent", using: wait)
    }

    private(set) var recentEdits: [RecentEdit] = []

    func reloadRecentEdits() async {
        // The share extension edits one screenshot: an edit of several would decode past its memory limit.
        recentEdits = await recents.list(maxImages: SharedContainer.isExtension ? 1 : nil)
    }

    var hasOtherRecentEdits: Bool { recentEdits.contains { $0.id != recentID } }

    /// What opening another Recent did. A keep that fails leaves this editor where it is.
    enum SwitchResult {
        case opened(EditorModel)
        case notKept
        case missing
    }

    func switched(to id: UUID) async -> SwitchResult {
        // A scan still running is part of this edit. Skipping it used to drop the boxes it was about to add.
        guard await keepEdits() else { return .notKept }
        let keeping = Self.defaultPhotoIDs(in: defaults)
        // The share extension is ended by iOS at about 120 MB, so it opens another Recent at its own budget.
        let pixelBudget = SharedContainer.isExtension ? ImageLoader.extensionPixelCount : ImageLoader.maxPixelCount
        guard id != recentID, let document = try? await recents.load(id, keeping: keeping, pixelBudget: pixelBudget)
        else { return .missing }
        return .opened(
            EditorModel(
                document: document, recentID: id, defaults: defaults, previewMaxPixel: previewMaxPixel,
                recents: recents, analytics: analytics))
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
                case .redaction(let id):
                    image.redactions.removeAll { $0.id == id }
                case .stroke(let id), .arrow(let id), .text(let id):
                    // The marks over it are shown on their own layers, over the lifted one (`liftCover`).
                    image.removeMarks(Set([id] + image.marks(over: id).map(\.id)))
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
            let hold = compositionHold
            if let lastRender, lastRender.document == input, lastRender.hold == hold,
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
                try? Renderer.render(
                    input, maxPixel: maxPixel, cache: cache, prunesCache: prunes, holding: hold)
            }.value
            previewRenders += 1
            lastRender = (input, maxPixel, hold)
            // A failed render keeps the last good preview. Export fails with its own error.
            if let image {
                preview = image
                previewDocument = input
                previewHold = hold
                showPreview(lifting: heldToken, landed: landedToken)
            } else if !didTrackPreviewFailure {
                didTrackPreviewFailure = true
                analytics.track(.previewFailed())
            }
        }
        renderTask = nil
    }

    private func showPreview(lifting heldToken: Int?, landed landedToken: Int?) {
        if previewLiftToken != heldToken { previewLiftToken = heldToken }
        guard let landedToken, let landed = lift, landed.token == landedToken, !landed.isHeld else { return }
        lift = nil
        liftLayer = nil
        liftCover = nil
    }

    // MARK: Lifted marks

    private func liftMark(_ mark: Selection) {
        liftCount += 1
        lift = Lift(token: liftCount, mark: mark, imageID: document.activeImageID)
        liftLayer = nil
        liftCover = nil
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

    private func holdLiftForPlacement(of id: UUID) -> Int? {
        guard var held = lift, held.isHeld, held.mark == .redaction(id) else { return nil }
        held.landsAfterPlacement = true
        lift = held
        return held.token
    }

    func liftedMark(_ lift: Lift) -> Mark? {
        guard let image = document.images.first(where: { $0.id == lift.imageID }) else { return nil }
        switch lift.mark {
        case .stroke(let id): return image.strokes.first { $0.id == id }.map(Mark.stroke)
        case .arrow(let id): return image.arrows.first { $0.id == id }.map(Mark.arrow)
        case .text(let id): return image.texts.first { $0.id == id }.map(Mark.note)
        case .redaction: return nil
        }
    }

    /// Latest wins, as `scheduleRender`. The lifted mark is drawn alone again only when it changed by more than a
    /// move: the canvas shifts the layer it has for a move. The marks over it are drawn once for the lift.
    private func scheduleLayerRender() {
        guard layerTask == nil else { return }
        layerTask = Task { [weak self] in await self?.layerLoop() }
    }

    private func layerLoop() async {
        while let lift = self.lift, let mark = liftedMark(lift) {
            let isShown = liftLayer.map { $0.mark == mark || $0.mark.isMoved(to: mark) } ?? false
            let over =
                liftCover?.token == lift.token
                ? nil : document.images.first(where: { $0.id == lift.imageID })?.marks(over: mark.id)
            if isShown, over == nil { break }
            let doc = document
            let maxPixel = renderMaxPixel
            let imageID = lift.imageID
            let (layer, cover) = await Task.detached(priority: .userInitiated) {
                var layer: MarkLayer?
                if !isShown { layer = try? MarkLayer.render(mark, of: imageID, in: doc, maxPixel: maxPixel) }
                let cover = over?.compactMap { try? MarkLayer.render($0, of: imageID, in: doc, maxPixel: maxPixel) }
                return (layer, cover)
            }.value
            if !isShown { layerRenders += 1 }
            // A newer lift draws its own mark next.
            guard self.lift?.token == lift.token else { continue }
            if let cover { liftCover = (lift.token, cover) }
            if isShown { continue }
            liftLayer = layer
            if layer == nil { break }
        }
        layerTask = nil
    }

    func renderIdle() async {
        while let task = renderTask ?? layerTask { await task.value }
    }

    private var renderMaxPixel: Int? {
        guard draft != nil, let cap = previewGestureMaxPixel else { return previewMaxPixel }
        return previewMaxPixel.map { min($0, cap) } ?? cap
    }

    private static func covers(_ rendered: Int?, _ wanted: Int?) -> Bool {
        guard let rendered else { return true }
        guard let wanted else { return false }
        return rendered >= wanted
    }
}
