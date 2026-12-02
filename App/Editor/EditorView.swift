import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The editor sits on the same warm page as Home: Done on the left, export on the right, and one compact bottom bar
/// with the four pastel tools and Copy. A drag on the image hides an area. It follows the system appearance.
struct EditorView: View {
    @State private var model: EditorModel
    @State private var toast: Toast?
    @State private var isPhotosAccessDenied = false
    @State private var isCopying = false
    @State private var isSaving = false
    @State private var didCopy = false
    @State private var successCount = 0
    @State private var failureCount = 0
    @Environment(PurchaseStore.self) private var store
    @Environment(\.openURL) private var openURL
    @AppStorage("didShowDrawHint") private var didShowDrawHint = false
    private let onClose: () -> Void

    /// `recents` is nil in the share extension, where a Recent edit could never be seen.
    init(source: SourceImage, recents: RecentStore? = .shared, onClose: @escaping () -> Void) {
        _model = State(initialValue: EditorModel(source: source, recents: recents))
        self.onClose = onClose
    }

    init(document: ShotDocument, recentID: UUID, onClose: @escaping () -> Void) {
        _model = State(initialValue: EditorModel(document: document, recentID: recentID))
        self.onClose = onClose
    }

    var body: some View {
        EditorCanvas(model: model)
            .background { Theme.page.ignoresSafeArea() }
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .overlay { copiedHUD }
            .overlay(alignment: .top) { toastView }
            .overlay(alignment: .top) { textResultBar }
            .onChange(of: model.notice) { _, notice in
                if let notice { show(Toast(message: notice.message, symbol: "info.circle.fill")) }
            }
            .onChange(of: model.recognized) { _, copy in
                guard let copy else { return }
                UIPasteboard.general.string = copy.text
                successCount += 1
            }
            .onAppear(perform: showDrawHintOnce)
            .animation(.snappy, value: model.panel)
            .animation(.snappy, value: model.selectedRedactionID)
            .sheet(item: $model.panel) { tool in
                panel(for: tool)
                    .foregroundStyle(Theme.ink)
                    .presentationDetents([.height(tool.panelHeight)])
                    .presentationBackgroundInteraction(.enabled(upThrough: .height(tool.panelHeight)))
                    .presentationBackground(Theme.page)
                    .presentationDragIndicator(.visible)
                    .tint(Theme.ink)
            }
            .foregroundStyle(Theme.ink)
            .tint(Theme.ink)
            .sensoryFeedback(.success, trigger: successCount)
            .sensoryFeedback(.error, trigger: failureCount)
            .alert("Allow Photos Access", isPresented: $isPhotosAccessDenied) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Shott needs permission to add images to your library. You can allow it in Settings.")
            }
    }

    // MARK: Top bar

    /// One row: Done and history on the left, the output size in the middle, export on the right.
    private var topBar: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                doneControl
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .accessibilityIdentifier("editor.done")

                HStack(spacing: 0) {
                    historyButton("arrow.uturn.backward", label: "Undo", isEnabled: model.canUndo) { model.undo() }
                        .accessibilityIdentifier("editor.undo")
                    historyButton("arrow.uturn.forward", label: "Redo", isEnabled: model.canRedo) { model.redo() }
                        .accessibilityIdentifier("editor.redo")
                }
                .glassEffect(.regular, in: .capsule)

                Spacer(minLength: 0)
                sizeLabel
                Spacer(minLength: 0)

                exportMenu
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Share")
                    .accessibilityIdentifier("export.share")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }

    private var sizeLabel: some View {
        let size = model.outputSize
        return Text(verbatim: "\(size.width) × \(size.height)")
            .font(.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(.secondary)
            .contentTransition(.numericText())
            .animation(.snappy, value: size)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityLabel(Text(verbatim: "Output size \(size.width) by \(size.height) pixels"))
            .accessibilityIdentifier("editor.size")
    }

    /// With edits, Done asks what to do with them, as the system editor does. Without edits it just closes.
    @ViewBuilder private var doneControl: some View {
        if model.canUndo {
            Menu {
                Button("Copy and Close", systemImage: "doc.on.doc") { copy() }
                Button("Save to Photos", systemImage: "square.and.arrow.down") { save() }
                if model.keepsRecents {
                    Button("Keep in Recent", systemImage: "clock.arrow.circlepath") { keepAndClose() }
                    Button("Delete", systemImage: "trash", role: .destructive) { deleteAndClose() }
                } else {
                    Button("Discard", systemImage: "trash", role: .destructive) { onClose() }
                }
            } label: {
                doneLabel
            }
        } else {
            Button(action: onClose) { doneLabel }
        }
    }

    private var doneLabel: some View {
        Text("Done")
            .font(.body.weight(.semibold))
            .frame(minWidth: 44, minHeight: 30)
    }

    private func historyButton(
        _ symbol: String, label: String, isEnabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 42, height: 44)
                .contentShape(.rect)
                .opacity(isEnabled ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }

    private var isLocked: Bool { !store.isPro && !requiresPro(model.document).isEmpty }

    /// Share, Save and Copy in one menu, so the bottom bar keeps only the fastest one.
    private var exportMenu: some View {
        Menu {
            if isLocked {
                Button("Share", systemImage: "square.and.arrow.up") { store.authorize(model.document) }
            } else {
                ShareLink(item: ShotPNG(document: model.document), preview: sharePreview) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            }
            Button("Save to Photos", systemImage: "square.and.arrow.down") { save() }
                .accessibilityIdentifier("export.save")
            Button("Copy", systemImage: "doc.on.doc") { copy() }
        } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.body.weight(.semibold))
                .frame(width: 30, height: 30)
        }
    }

    private var sharePreview: SharePreview<Image, Never> {
        if let preview = model.preview {
            SharePreview("Screenshot", image: Image(decorative: preview, scale: 1))
        } else {
            SharePreview("Screenshot", image: Image(systemName: "photo"))
        }
    }

    // MARK: Bottom bar

    private static let barHeight: CGFloat = 56

    /// One compact glass bar: the four tools, and Copy at the trailing end. A box picked on the image adds its own
    /// bar above, to switch how it hides. The canvas gets the rest of the screen.
    @ViewBuilder private var bottomBar: some View {
        if let panel = model.panel {
            Color.clear
                .frame(height: panel.panelHeight)
        } else {
            HStack(spacing: 8) {
                EditorTools(model: model)
                Spacer(minLength: 0)
                copyButton
            }
            .padding(.horizontal, 6)
            .frame(height: Self.barHeight)
            .glassEffect(.regular, in: .capsule)
            // Floats above the bar instead of taking space, so the image keeps its size when a box is picked.
            .overlay(alignment: .bottom) {
                if model.selectedRedaction != nil {
                    RedactionBar(model: model)
                        .offset(y: -(Self.barHeight + 10))
                        .transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// Copy is the fastest way out: it renders at full resolution, so it shows progress and ignores repeat taps.
    private var copyButton: some View {
        Button {
            copy()
        } label: {
            HStack(spacing: 6) {
                if isCopying {
                    ProgressView()
                        .tint(Theme.page)
                } else {
                    Image(systemName: didCopy ? "checkmark" : isLocked ? "lock.fill" : "doc.on.doc.fill")
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(didCopy ? "Copied" : "Copy")
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Theme.page)
            .padding(.horizontal, 18)
            .frame(height: 44)
            .background(Theme.ink, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(isCopying)
        .accessibilityIdentifier("export.copy")
    }

    @ViewBuilder private func panel(for tool: EditorTool) -> some View {
        switch tool {
        case .backdrop:
            BackdropPanel(model: model) { message, symbol in show(Toast(message: message, symbol: symbol)) }
        case .crop:
            CropPanel(model: model)
        case .redact:
            RedactPanel(model: model)
        case .text:
            TextPanel(model: model)
        }
    }

    // MARK: Feedback

    @ViewBuilder private var copiedHUD: some View {
        if didCopy {
            CopiedHUD()
                .transition(.scale(scale: 0.9).combined(with: .opacity))
        }
    }

    /// The Text tool's result. The text is already on the clipboard. The bar offers what can be done with it next.
    @ViewBuilder private var textResultBar: some View {
        if let copy = model.recognized {
            HStack(spacing: 10) {
                Label {
                    Text(copy.lineCount == 1 ? "Copied 1 line" : "Copied \(copy.lineCount) lines")
                } icon: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.green)
                }
                .font(.subheadline.weight(.semibold))
                .accessibilityElement(children: .combine)
                .accessibilityValue(copy.text)
                .accessibilityIdentifier("text.result")

                if copy.canJoinLines {
                    Button("Join lines") { model.joinRecognizedLines() }
                        .accessibilityIdentifier("text.join")
                }
                if let link = copy.link {
                    Button("Open link") { openURL(link) }
                        .accessibilityIdentifier("text.openLink")
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .glassEffect(.regular, in: .capsule)
            .padding(.top, 60)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    @ViewBuilder private var toastView: some View {
        if let toast {
            Label {
                Text(toast.message)
            } icon: {
                Image(systemName: toast.symbol)
                    .foregroundStyle(toast.isSuccess ? Color.green : Color.primary)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .capsule)
            .padding(.top, 60)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityIdentifier("toast")
        }
    }

    /// The first time the editor opens, it says that a drag on the image hides an area.
    private func showDrawHintOnce() {
        guard !didShowDrawHint else { return }
        didShowDrawHint = true
        show(Toast(message: "Drag on the image to hide something", symbol: "hand.draw"), for: .seconds(3))
    }

    private func show(_ next: Toast, for duration: Duration = .seconds(1.8)) {
        withAnimation(.snappy) { toast = next }
        Task {
            try? await Task.sleep(for: duration)
            if toast == next {
                withAnimation(.snappy) { toast = nil }
            }
        }
    }

    // MARK: Actions

    private func copy() {
        guard !isCopying, !didCopy, store.authorize(model.document) else { return }
        isCopying = true
        Task {
            guard let png = try? await model.exportPNG() else {
                isCopying = false
                exportFailed()
                return
            }
            UIPasteboard.general.setData(png, forPasteboardType: UTType.png.identifier)
            isCopying = false
            successCount += 1
            withAnimation(.snappy) { didCopy = true }
            let shown = ContinuousClock.now
            await model.saveToRecents()
            let remaining = Duration.milliseconds(1000) - shown.duration(to: .now)
            if remaining > .zero { try? await Task.sleep(for: remaining) }
            onClose()
        }
    }

    private func save() {
        guard !isSaving, store.authorize(model.document) else { return }
        isSaving = true
        Task {
            guard let png = try? await model.exportPNG() else {
                isSaving = false
                exportFailed()
                return
            }
            let result = await PhotoLibrary.add(png)
            if result == .saved { await model.saveToRecents() }
            isSaving = false
            switch result {
            case .saved:
                successCount += 1
                show(Toast(message: "Saved to Photos", symbol: "checkmark.circle.fill", isSuccess: true))
            case .photosDenied:
                failureCount += 1
                isPhotosAccessDenied = true
            case .saveFailed:
                failureCount += 1
                show(Toast(message: "Couldn't save. Try again.", symbol: "exclamationmark.triangle.fill"))
            }
        }
    }

    /// A redaction that cannot be burned in blocks the export. Hidden pixels never leave the app.
    private func exportFailed() {
        failureCount += 1
        show(
            Toast(
                message: "Couldn't hide the redacted areas, so nothing was exported.",
                symbol: "exclamationmark.triangle.fill"))
    }

    private func keepAndClose() {
        Task {
            if await model.saveToRecents() {
                onClose()
            } else {
                failureCount += 1
                show(Toast(message: "Couldn't keep this edit. Try again.", symbol: "exclamationmark.triangle.fill"))
            }
        }
    }

    private func deleteAndClose() {
        Task {
            await model.deleteFromRecents()
            onClose()
        }
    }
}

/// The Copied confirmation: a hand-drawn check that draws itself, with two sparkles.
private struct CopiedHUD: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    var body: some View {
        VStack(spacing: 10) {
            DoodleCheck()
                .trim(from: 0, to: progress)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                .frame(width: 76, height: 76)
                .overlay(alignment: .topTrailing) { sparkle(18).offset(x: 16, y: -8) }
                .overlay(alignment: .bottomLeading) { sparkle(11).offset(x: -14, y: 2) }
            Text("Copied")
                .font(Theme.title(.headline, weight: .bold))
        }
        .padding(.horizontal, 34)
        .padding(.vertical, 24)
        .glassEffect(.regular, in: .rect(cornerRadius: 36, style: .continuous))
        .onAppear {
            if reduceMotion {
                progress = 1
            } else {
                withAnimation(.easeOut(duration: 0.45)) { progress = 1 }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func sparkle(_ size: CGFloat) -> some View {
        DoodleSparkle()
            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
            .frame(width: size, height: size)
            .opacity(progress)
    }
}

private struct Toast: Equatable {
    let id = UUID()
    let message: String
    let symbol: String
    var isSuccess = false
}
