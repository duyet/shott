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
        case .backdrop: "rectangle.inset.filled"
        case .crop: "crop"
        case .redact: "eye.slash"
        case .text: "text.viewfinder"
        }
    }

    /// The sheet's resting height; the canvas shrinks by this much so the image stays visible above it.
    var panelHeight: CGFloat {
        switch self {
        case .backdrop: 348
        case .crop: 140
        case .redact: 184
        case .text: 172
        }
    }
}

enum RedactKind: String, CaseIterable, Identifiable {
    case pixelate, erase, textOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pixelate: "Pixelate"
        case .erase: "Erase"
        case .textOnly: "Text only"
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

    private(set) var history: History { didSet { scheduleRender() } }
    /// Edits in flight during a drag. They render live and become one undo step when the drag ends.
    private var draft: ShotDocument? { didSet { scheduleRender() } }
    var panel: EditorTool? {
        didSet {
            guard panel != oldValue else { return }
            endGesture()
            selectedRedactionID = nil
            if panel != .text { recognized = nil }
            scheduleRender()
        }
    }
    var cropAspect: CropAspect = .free
    private(set) var preview: CGImage?
    var previewMaxPixel: Int? { didSet { if previewMaxPixel != oldValue { scheduleRender() } } }
    /// The Recent entry this edit is kept in, once it has been saved or when it was reopened from Home.
    private(set) var recentID: UUID?
    /// Erase is the default: pixelated text can sometimes be read back.
    var redactKind: RedactKind = .erase
    private(set) var selectedRedactionID: UUID?
    /// The area Vision is reading right now. The canvas shows a spinner there.
    private(set) var pendingSelection: PixelRect?
    private(set) var recognized: RecognizedCopy?
    private(set) var notice: EditorNotice?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let recents: RecentStore
    @ObservationIgnored private var renderTask: Task<Void, Never>?
    @ObservationIgnored private var lastRender: (document: ShotDocument, maxPixel: Int?)?
    @ObservationIgnored private var pendingCommit: Task<Void, Never>?

    init(
        source: SourceImage, defaults: UserDefaults = .standard, previewMaxPixel: Int? = 1600,
        recents: RecentStore = .shared
    ) {
        self.defaults = defaults
        self.recents = recents
        self.history = History(ShotDocument(source: source, backdrop: Self.storedDefault(in: defaults)))
        self.previewMaxPixel = previewMaxPixel
        scheduleRender()
    }

    /// Reopens a Recent edit exactly as it was left. The stored default backdrop is not applied again.
    init(
        document: ShotDocument, recentID: UUID, defaults: UserDefaults = .standard, previewMaxPixel: Int? = 1600,
        recents: RecentStore = .shared
    ) {
        self.defaults = defaults
        self.recents = recents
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

    /// Adds a redaction over `rect`, in source pixels. Text only asks Vision for the word boxes once and stores them.
    func redact(_ rect: PixelRect) async {
        let mode: RedactMode
        switch redactKind {
        case .pixelate:
            mode = .pixelate
        case .erase:
            mode = .erase
        case .textOnly:
            pendingSelection = rect
            let boxes = try? await TextFinder.wordBoxes(in: document.source.cgImage, rect: rect)
            pendingSelection = nil
            guard let boxes, !boxes.isEmpty else {
                notice = EditorNotice(message: "No text found there.")
                return
            }
            mode = .textOnly(boxes: boxes)
        }
        let redaction = Redaction(rect: rect, mode: mode)
        apply { $0.redactions.append(redaction) }
        selectedRedactionID = redaction.id
    }

    /// Selects the topmost redaction under a source-pixel point, or clears the selection.
    func selectRedaction(at point: CGPoint) {
        selectedRedactionID = document.redactions.last { $0.rect.cgRect.contains(point) }?.id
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
        guard let edit = try? await recents.save(document, id: recentID) else { return false }
        recentID = edit.id
        return true
    }

    func deleteFromRecents() async {
        guard let recentID else { return }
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
