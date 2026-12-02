import CoreGraphics
import Foundation
import Observation

enum EditorTool: String, CaseIterable, Identifiable {
    case backdrop, crop, redact, text

    var id: String { rawValue }

    var title: String {
        switch self {
        case .backdrop: "Backdrop"
        case .crop: "Crop"
        case .redact: "Redact"
        case .text: "Text"
        }
    }

    var symbol: String {
        switch self {
        case .backdrop: "paintpalette"
        case .crop: "crop"
        case .redact: "eye.slash"
        case .text: "text.viewfinder"
        }
    }

    /// The sheet's resting height; the canvas shrinks by this much so the image stays visible above it.
    var panelHeight: CGFloat {
        switch self {
        case .backdrop: 356
        case .crop: 150
        case .redact: 236
        case .text: 184
        }
    }
}

enum RedactKind: String, CaseIterable, Identifiable {
    case blur, pixelate, erase, textOnly

    var id: String { rawValue }

    init(_ mode: RedactMode) {
        switch mode {
        case .blur: self = .blur
        case .pixelate: self = .pixelate
        case .erase: self = .erase
        case .textOnly: self = .textOnly
        }
    }

    var title: String {
        switch self {
        case .blur: "Blur"
        case .pixelate: "Pixelate"
        case .erase: "Erase"
        case .textOnly: "Hide text"
        }
    }

    var symbol: String {
        switch self {
        case .blur: "drop.halffull"
        case .pixelate: "squareshape.split.3x3"
        case .erase: "eraser"
        case .textOnly: "text.badge.xmark"
        }
    }

    var hint: String {
        switch self {
        case .blur: "Blur smudges the area into soft color. Use Erase for passwords and codes."
        case .pixelate: "Pixelate turns the area into big blocks. Use Erase for passwords and codes."
        case .erase: "Erase fills the area from its edges, so nothing of it is exported."
        case .textOnly: "Hide text erases only the words Shott finds in the box and keeps the rest."
        }
    }
}

/// A one-line message for the editor to show. The id makes two equal messages in a row distinct.
struct EditorNotice: Equatable {
    let id = UUID()
    let message: String
}

enum ExportError: Error {
    /// A redaction could not be burned in. Nothing is exported, so hidden pixels never leave the app.
    case redactionFailed
}

@Observable @MainActor
final class EditorModel {
    static let defaultBackdropKey = "defaultBackdrop"
    static let redactKindKey = "redactKind"

    private(set) var history: History { didSet { scheduleRender() } }
    /// Edits in flight during a drag. They render live and become one undo step when the drag ends.
    private var draft: ShotDocument? { didSet { scheduleRender() } }
    var panel: EditorTool? {
        didSet {
            guard panel != oldValue else { return }
            endGesture()
            // A box picked on the image stays picked when the Redact panel opens over it.
            if !(oldValue == nil && panel == .redact) { selectedRedactionID = nil }
            if panel != .text { recognized = nil }
            scheduleRender()
        }
    }
    var cropAspect: CropAspect = .free
    private(set) var preview: CGImage?
    var previewMaxPixel: Int? { didSet { if previewMaxPixel != oldValue { scheduleRender() } } }
    /// The Recent entry this edit is kept in, once it has been saved or when it was reopened from Home.
    private(set) var recentID: UUID?
    /// The mode new boxes get. Erase is the default, because pixelated text can sometimes be read back. The last
    /// mode picked is remembered.
    private(set) var redactKind: RedactKind
    private(set) var selectedRedactionID: UUID?
    /// The area Vision is reading right now. The canvas shows a spinner there.
    private(set) var pendingSelection: PixelRect?
    private(set) var recognized: RecognizedCopy?
    private(set) var notice: EditorNotice?

    @ObservationIgnored private let defaults: UserDefaults
    /// Nil in the share extension: its container is not the app's, so a Recent saved there would never show.
    @ObservationIgnored private let recents: RecentStore?
    @ObservationIgnored private var renderTask: Task<Void, Never>?
    @ObservationIgnored private var lastRender: (document: ShotDocument, maxPixel: Int?)?
    @ObservationIgnored private var pendingCommit: Task<Void, Never>?

    init(
        source: SourceImage, defaults: UserDefaults = .standard, previewMaxPixel: Int? = 1600,
        recents: RecentStore? = .shared
    ) {
        self.defaults = defaults
        self.recents = recents
        self.redactKind = Self.storedRedactKind(in: defaults)
        self.history = History(ShotDocument(source: source, backdrop: Self.storedDefault(in: defaults)))
        self.previewMaxPixel = previewMaxPixel
        scheduleRender()
    }

    /// Reopens a Recent edit exactly as it was left. The stored default backdrop is not applied again.
    init(
        document: ShotDocument, recentID: UUID, defaults: UserDefaults = .standard, previewMaxPixel: Int? = 1600,
        recents: RecentStore? = .shared
    ) {
        self.defaults = defaults
        self.recents = recents
        self.redactKind = Self.storedRedactKind(in: defaults)
        self.recentID = recentID
        self.history = History(document)
        self.previewMaxPixel = previewMaxPixel
        scheduleRender()
    }

    var document: ShotDocument { draft ?? history.current }
    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }
    var outputSize: PixelSize { Layout.canvas(for: document).size }
    var isCropping: Bool { panel == .crop }
    /// The Redact and Text tools take drags on the image.
    var isSelecting: Bool { panel == .redact || panel == .text }
    /// A drag on the image draws a box. With no panel open it hides an area, as the Redact tool does.
    var drawsOnImage: Bool { panel == nil || isSelecting }
    /// Whether Done can keep the edit in Recent.
    var keepsRecents: Bool { recents != nil }
    var isCropped: Bool { document.crop != PixelRect(document.source.pixelSize) }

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

    func undo() {
        endGesture()
        history.undo()
    }

    func redo() {
        endGesture()
        history.redo()
    }

    func open(_ tool: EditorTool) {
        if tool == .backdrop, document.backdrop == nil {
            apply { $0.backdrop = Self.storedDefault(in: defaults) ?? Backdrop() }
        }
        panel = tool
    }

    func removeBackdrop() {
        endGesture()
        apply { $0.backdrop = nil }
        panel = nil
    }

    @discardableResult
    func setBackdropAsDefault() -> Bool {
        guard let backdrop = document.backdrop, let data = try? JSONEncoder().encode(backdrop) else { return false }
        defaults.set(data, forKey: Self.defaultBackdropKey)
        return true
    }

    func clearDefaultBackdrop() {
        defaults.removeObject(forKey: Self.defaultBackdropKey)
    }

    static func storedDefault(in defaults: UserDefaults) -> Backdrop? {
        guard let data = defaults.data(forKey: defaultBackdropKey) else { return nil }
        return try? JSONDecoder().decode(Backdrop.self, from: data)
    }

    func setCropAspect(_ aspect: CropAspect) {
        cropAspect = aspect
        let size = document.source.pixelSize
        guard let ratio = aspect.ratio(for: size) else { return }
        apply { $0.crop = CropGeometry.centeredRect(ratio: ratio, in: size) }
    }

    func resetCrop() {
        cropAspect = .free
        apply { $0.crop = PixelRect($0.source.pixelSize) }
    }

    func exportPNG() async throws -> Data {
        endGesture()
        let document = document
        let png = await Task.detached(priority: .userInitiated) {
            try? Exporter.pngData(Renderer.render(document))
        }.value
        guard let png else { throw ExportError.redactionFailed }
        return png
    }

    // MARK: Redact

    var selectedRedaction: Redaction? {
        guard let id = selectedRedactionID else { return nil }
        return document.redactions.first { $0.id == id }
    }

    /// Adds a redaction over `rect`, in source pixels, in the current mode, and selects it.
    func redact(_ rect: PixelRect) async {
        guard let mode = await mode(for: redactKind, over: rect) else { return }
        let redaction = Redaction(rect: rect, mode: mode)
        apply { $0.redactions.append(redaction) }
        selectedRedactionID = redaction.id
    }

    /// Picks the mode for new boxes. When a box is selected, it switches that box too.
    func chooseRedactKind(_ kind: RedactKind) async {
        redactKind = kind
        defaults.set(kind.rawValue, forKey: Self.redactKindKey)
        guard let selected = selectedRedaction, RedactKind(selected.mode) != kind else { return }
        guard let mode = await mode(for: kind, over: selected.rect) else { return }
        setMode(mode, of: selected.id)
    }

    /// Moves or resizes the selected box during a drag. Call `beginGesture` first and `finishReshape` at the end.
    func reshapeSelectedRedaction(_ rect: PixelRect) {
        guard let id = selectedRedactionID else { return }
        apply { document in
            guard let index = document.redactions.firstIndex(where: { $0.id == id }) else { return }
            document.redactions[index].rect = rect
        }
    }

    /// Ends a move or resize as one undo step. A Hide text box finds its words again in the new area, and erases
    /// the whole area when it finds none, so a word it hid before never shows again.
    func finishReshape() async {
        if let selected = selectedRedaction, case .textOnly = selected.mode, draft != nil {
            let boxes = await wordBoxes(in: selected.rect)
            let mode: RedactMode = if let boxes { .textOnly(boxes: boxes) } else { .erase }
            setMode(mode, of: selected.id)
        }
        endGesture()
    }

    /// Selects the topmost redaction under a source-pixel point, or clears the selection.
    func selectRedaction(at point: CGPoint) {
        selectedRedactionID = document.redactions.last { $0.rect.cgRect.contains(point) }?.id
    }

    func deselectRedaction() {
        selectedRedactionID = nil
    }

    /// The stored mode for a kind. Hide text asks Vision for the word boxes once, so rendering never runs it.
    private func mode(for kind: RedactKind, over rect: PixelRect) async -> RedactMode? {
        switch kind {
        case .blur: return .blur
        case .pixelate: return .pixelate
        case .erase: return .erase
        case .textOnly:
            guard let boxes = await wordBoxes(in: rect) else {
                notice = EditorNotice(message: "No text found there.")
                return nil
            }
            return .textOnly(boxes: boxes)
        }
    }

    private func wordBoxes(in rect: PixelRect) async -> [PixelRect]? {
        pendingSelection = rect
        let boxes = try? await TextFinder.wordBoxes(in: document.source.cgImage, rect: rect)
        pendingSelection = nil
        guard let boxes, !boxes.isEmpty else { return nil }
        return boxes
    }

    private func setMode(_ mode: RedactMode, of id: UUID) {
        apply { document in
            guard let index = document.redactions.firstIndex(where: { $0.id == id }) else { return }
            document.redactions[index].mode = mode
        }
    }

    private static func storedRedactKind(in defaults: UserDefaults) -> RedactKind {
        defaults.string(forKey: redactKindKey).flatMap(RedactKind.init(rawValue:)) ?? .erase
    }

    func deleteSelectedRedaction() {
        guard let id = selectedRedactionID else { return }
        apply { $0.redactions.removeAll { $0.id == id } }
        selectedRedactionID = nil
    }

    // MARK: Text

    /// Reads the text and QR codes in `rect`, in source pixels. The editor copies the result.
    func recognize(_ rect: PixelRect) async {
        pendingSelection = rect
        let items = try? await TextFinder.recognize(in: document.source.cgImage, rect: rect)
        pendingSelection = nil
        guard let copy = RecognizedCopy(items ?? []) else {
            notice = EditorNotice(message: "No text or QR code found there.")
            return
        }
        recognized = copy
    }

    func recognizeAll() async {
        await recognize(document.crop)
    }

    func joinRecognizedLines() {
        recognized = recognized?.joiningLines()
    }

    func clearRecognized() {
        recognized = nil
    }

    /// Keeps the edit in Recent. The first save makes the entry and later saves update it.
    @discardableResult
    func saveToRecents() async -> Bool {
        endGesture()
        guard let recents, let edit = try? await recents.save(document, id: recentID) else { return false }
        recentID = edit.id
        return true
    }

    func deleteFromRecents() async {
        guard let recents, let recentID else { return }
        try? await recents.delete(recentID)
        self.recentID = nil
    }

    /// While cropping, the canvas shows the whole source so the crop handles have somewhere to go.
    private var renderInput: ShotDocument {
        var input = document
        if isCropping {
            input.crop = PixelRect(input.source.pixelSize)
            input.backdrop = nil
        } else if isSelecting {
            // The crop alone, so a drag on screen maps straight to source pixels.
            input.backdrop = nil
        }
        return input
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
            let input = renderInput
            let maxPixel = previewMaxPixel
            if let lastRender, lastRender.document == input, lastRender.maxPixel == maxPixel { break }
            let image = await Task.detached(priority: .userInitiated) {
                try? Renderer.render(input, maxPixel: maxPixel)
            }.value
            lastRender = (input, maxPixel)
            // A failed render keeps the last good preview. Export fails with its own error.
            if let image { preview = image }
        }
        renderTask = nil
    }
}
