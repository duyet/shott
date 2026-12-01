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

    var isAvailable: Bool { self == .backdrop || self == .crop }

    /// The sheet's resting height; the canvas shrinks by this much so the image stays visible above it.
    var panelHeight: CGFloat {
        switch self {
        case .backdrop: 380
        case .crop, .redact, .text: 190
        }
    }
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
            scheduleRender()
        }
    }
    var cropAspect: CropAspect = .free
    private(set) var preview: CGImage?
    var previewMaxPixel: Int? { didSet { if previewMaxPixel != oldValue { scheduleRender() } } }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var renderTask: Task<Void, Never>?
    @ObservationIgnored private var lastRender: (document: ShotDocument, maxPixel: Int?)?
    @ObservationIgnored private var pendingCommit: Task<Void, Never>?

    init(source: SourceImage, defaults: UserDefaults = .standard, previewMaxPixel: Int? = 1600) {
        self.defaults = defaults
        self.history = History(ShotDocument(source: source, backdrop: Self.storedDefault(in: defaults)))
        self.previewMaxPixel = previewMaxPixel
        scheduleRender()
    }

    var document: ShotDocument { draft ?? history.current }
    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }
    var outputSize: PixelSize { Layout.canvas(for: document).size }
    var isCropping: Bool { panel == .crop }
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
        guard tool.isAvailable else { return }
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

    func exportPNG() async -> Data {
        endGesture()
        let document = document
        return await Task.detached(priority: .userInitiated) {
            Exporter.pngData(Renderer.render(document))
        }.value
    }

    /// While cropping, the canvas shows the whole source so the crop handles have somewhere to go.
    private var renderInput: ShotDocument {
        guard isCropping else { return document }
        var full = document
        full.crop = PixelRect(full.source.pixelSize)
        full.backdrop = nil
        return full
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
                Renderer.render(input, maxPixel: maxPixel)
            }.value
            lastRender = (input, maxPixel)
            preview = image
        }
        renderTask = nil
    }
}
