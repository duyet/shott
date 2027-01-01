import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct EditorView: View {
    @State private var model: EditorModel
    @State private var toast: Toast?
    @State private var isPhotosAccessDenied = false
    @State private var isCopying = false
    @State private var isSaving = false
    @State private var didCopy = false
    @State private var showsRecent = false
    @State private var isSwitching = false
    @State private var successCount = 0
    @State private var failureCount = 0
    @State private var coach: EditorTool?
    @State private var showsLayout = false
    /// Back was tapped and the edit could not be kept. The next Back leaves without it.
    @State private var didFailToKeep = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    @AppStorage(SettingKey.drawHint, store: SharedContainer.defaults) private var didShowDrawHint = false
    @AppStorage(SettingKey.backdropMarksHint, store: SharedContainer.defaults) private var didShowBackdropMarksHint =
        false
    @State private var barWidth: CGFloat = 0
    /// The dock's height in the rail, where it floats over the picture and the picture lifts what is picked into
    /// view. Measured from the dock as it lays out.
    @State private var dockCover: CGFloat = 0
    /// The height the action column has when the chrome is a rail. The keyboard can make it shorter than the column.
    @State private var railHeight: CGFloat = 0
    /// The window's chrome. The first pass is the phone upright look, then the real size replaces it, including a
    /// turn or a resize that never changes the size class.
    @State private var chrome = LayoutChrome.untilMeasured
    private var layout: LayoutStyle { chrome.style }
    private let onClose: () -> Void
    private let onCopy: (Data) -> Void
    private let hidesPrivateDetailsOnOpen: Bool

    /// The model is built once by whoever opens the shot (`OpenedShot`, the share extension). Building it here would
    /// run its init again on every pass of the parent's body, and each run decodes settings and can start a render.
    init(
        model: EditorModel, hidesPrivateDetailsOnOpen: Bool, onClose: @escaping () -> Void,
        onCopy: @escaping (Data) -> Void = { _ in }
    ) {
        _model = State(initialValue: model)
        self.onClose = onClose
        self.onCopy = onCopy
        self.hidesPrivateDetailsOnOpen = hidesPrivateDetailsOnOpen
    }

    var body: some View {
        arranged
            .background { Theme.page.ignoresSafeArea() }
            .overlay { copiedHUD }
            .overlay {
                if let coach {
                    ToolCoach(tool: coach) { self.coach = nil }
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .top) { toastView }
            .overlay(alignment: .top) { textResultBar }
            .onChange(of: model.notice) { _, notice in
                if let notice { show(Toast(message: notice.message, symbol: "info.circle.fill")) }
            }
            .onChange(of: model.panel) { _, panel in
                // A toast written for the bare editor, such as the first-run hint, is wrong over a tool.
                if panel != nil {
                    toast = nil
                    showsLayout = false
                }
                if let panel { showBackdropMarksHintOnce(for: panel) }
            }
            .onChange(of: model.trayTool) { _, tool in
                if tool != nil { showsRecent = false }
            }
            .onChange(of: model.showsDock) { _, shows in
                if !shows { showsRecent = false }
            }
            .onChange(of: model.showsScreenshots) { _, shows in
                showsLayout = shows
            }
            .onAppear {
                let arguments = ProcessInfo.processInfo.arguments
                if arguments.contains("-uitest"), !arguments.contains("-dockAtRest") { model.showsDock = true }
            }
            .onChange(of: model.recognized) { _, copy in
                guard let copy else { return }
                UIPasteboard.general.string = copy.text
                successCount += 1
                // The bar appears away from VoiceOver's focus, so the copy is read out, as the image copy is.
                AccessibilityNotification.Announcement(copy.lineCount == 1 ? "Copied 1 line" : "Copied text").post()
            }
            .onDisappear {
                model.trackClosed()
                Task { [model] in await model.keepEdits() }
            }
            .onChange(of: scenePhase) { _, phase in
                // iOS may end the app while it waits in the background.
                if phase == .background { model.keepEditsBeforeSuspension() }
            }
            .task(id: ObjectIdentifier(model)) { await model.reloadRecentEdits() }
            .task {
                if hidesPrivateDetailsOnOpen, EditorModel.autoHides(in: SharedContainer.defaults) {
                    if EditorModel.isMemoryLow {
                        model.reportAutoHideSkipped()
                    } else {
                        // Queued together, so a quick Back waits for every screenshot, not only the first.
                        let hidden = await model.hidePrivateDetails(inEach: model.document.images.map(\.id))
                        // "Hid 1 private detail" gets its time before the first-run hint takes its place.
                        if hidden > 0 { try? await Task.sleep(for: .seconds(2)) }
                    }
                }
                guard !Task.isCancelled else { return }
                showDrawHintOnce()
                // A reopened edit, or a new one with auto-hide off, has had no look. Its words are read once, so a tap
                // on a word hides it there too. Nothing is hidden by this.
                if !EditorModel.isMemoryLow { await model.readWords() }
            }
            .motion(.snappy, value: model.panel)
            .motion(.snappy, value: coach)
            .motion(.snappy, value: model.selection)
            .motion(.snappy, value: dockIsShown)
            .motion(.snappy, value: showsRecent)
            .motion(.snappy, value: layout)
            .background {
                WindowChromeReader { size in
                    let next = LayoutChrome.fitting(size)
                    if next != chrome { chrome = next }
                }
            }
            .environment(\.layoutStyle, layout)
            .foregroundStyle(Theme.ink)
            .tint(Theme.ink)
            .sensoryFeedback(.success, trigger: successCount)
            .sensoryFeedback(.error, trigger: failureCount)
            .sensoryFeedback(.impact(weight: .light), trigger: model.wordsHiddenByTap)
            .alert("Allow Photos Access", isPresented: $isPhotosAccessDenied) {
                if SharedContainer.isExtension {
                    Button("OK", role: .cancel) {}
                } else {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    Button("Cancel", role: .cancel) {}
                }
            } message: {
                Text("Shott needs permission to add images to your library. You can allow it in Settings.")
            }
    }

    // MARK: Arrangement

    /// The picture fills what the bars leave. Upright and on iPad the dock takes its own room at the bottom, so the
    /// picture re-fits above it instead of hiding under it. On a phone on its side the dock floats in the corner,
    /// since the height is short, and the picture lifts what is picked into view (`EditorCanvas.cover`).
    @ViewBuilder private var arranged: some View {
        let canvas = EditorCanvas(model: model, cover: layout == .rail && dockIsShown ? dockCover : 0)
            .id(ObjectIdentifier(model))
            .overlay(alignment: .top) {
                // A notice takes the top edge, so the size steps aside for it.
                OutputSizeLabel(size: model.outputSize)
                    .padding(.top, 2)
                    .opacity(toast == nil && model.recognized == nil ? 1 : 0)
            }
        switch layout {
        case .stacked, .wide:
            canvas
                .safeAreaInset(edge: .top, spacing: 0) { topBar }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: 0) {
                        dock
                        actionRow
                    }
                }
        case .rail:
            canvas
                .overlay(alignment: .bottomTrailing) { dock }
                .overlay(alignment: .topLeading) { railLeading.padding(8) }
                .safeAreaInset(edge: .trailing, spacing: 0) { actionRail }
        }
    }

    private static let topBarHeight: CGFloat = 54

    private var noticeInset: CGFloat { layout == .rail ? 28 : 28 + Self.topBarHeight }

    // MARK: Dock

    private var dockIsShown: Bool { model.dockIsShown || showsRecent }

    /// One row at rest, two while a tool or Recent is open, or with the strip of several screenshots.
    private var trayRowCount: Int {
        showsRecent || model.trayTool != nil || model.document.images.count > 1 ? 2 : 1
    }

    private var trayHeight: CGFloat {
        let rows = CGFloat(trayRowCount)
        let height = rows * Theme.target + (rows - 1) * TrayMetrics.gap + 2 * TrayMetrics.padding
        return height * min(max(textScale, 1), 1.3)
    }

    private var showsLayoutCard: Bool {
        showsLayout && model.trayTool == nil && !showsRecent && model.document.images.count > 1
    }

    @ViewBuilder private var dock: some View {
        if dockIsShown {
            Group {
                if layout == .rail {
                    HStack(alignment: .bottom, spacing: 8) {
                        coveringColumn { trayCard }
                        if !model.isEditingText { toolRail }
                    }
                    .padding(.trailing, 4)
                } else {
                    coveringColumn { dockCard }
                        .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 8)
            // The dock is an inset, so its height animates with the layout; a fade is all it needs.
            .motionTransition(.opacity)
        }
    }

    private func coveringColumn(@ViewBuilder card: () -> some View) -> some View {
        VStack(spacing: 8) {
            if showsLayoutCard {
                LayoutControls(model: model)
                    .motionTransition(.move(edge: .bottom).combined(with: .opacity))
            }
            card()
        }
        .motion(.snappy, value: showsLayoutCard)
        // The rail floats the dock over the picture, so the picture is told how much it covers.
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            dockCover = $0 + 8
        }
    }

    private var tray: some View {
        trayContent
            .frame(maxWidth: .infinity)
            .frame(height: trayHeight)
            .clipped()
            .motion(.snappy, value: trayHeight)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("editor.tray")
    }

    @ViewBuilder private var trayContent: some View {
        if showsRecent {
            RecentTray(
                edits: model.recentEdits, currentID: model.recentID, onPick: switchTo,
                onClose: { showsRecent = false })
        } else if let tool = model.trayTool {
            panel(for: tool)
        } else {
            ReadyTray(model: model, showsLayout: $showsLayout) {
                showsRecent = true
                Task { await model.reloadRecentEdits() }
            }
        }
    }

    /// The names fit from a 324 point dock (an iPhone SE).
    private var showsToolLabels: Bool { barWidth >= 324 && !dynamicTypeSize.isAccessibilitySize }
    /// A tap during Copy's "Copied" or while another edit opens would open a tool over the way out.
    private var toolsEnabled: Bool { !(isCopying || didCopy || isSwitching) }

    /// The tray over the tools, in one card. The card's measured width decides the names: the tools share the
    /// width, so a ViewThatFits would always pick the names, and with the tools inside one SwiftUI's async renderer
    /// ran their main-actor ForEach off the main thread and the app trapped on iPad.
    private var dockCard: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return VStack(spacing: 8) {
            tray
            if !model.isEditingText {
                EditorTools(
                    model: model, coach: $coach, showsLabels: showsToolLabels, rowWidth: barWidth - 8,
                    isEnabled: toolsEnabled
                )
                .padding(.horizontal, 4)
                .padding(.bottom, 3)
            }
        }
        .frame(maxWidth: chrome.dockWidth)
        .clipShape(shape)
        .floatingCard(shape)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            barWidth = $0
        }
    }

    private var trayCard: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return
            tray
            .frame(width: chrome.trayWidth)
            .clipShape(shape)
            .floatingCard(shape)
    }

    private var toolRail: some View {
        EditorTools(model: model, coach: $coach, axis: .vertical, showsLabels: false, isEnabled: toolsEnabled)
            .padding(.vertical, 6)
            .frame(width: 56)
            .floatingCard(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    @ViewBuilder private func panel(for tool: EditorTool) -> some View {
        switch tool {
        case .backdrop:
            BackdropPanel(model: model) { message, symbol in
                show(Toast(message: message, symbol: symbol))
            }
        case .crop:
            CropPanel(model: model)
        case .redact:
            RedactPanel(model: model)
        case .draw:
            DrawPanel(model: model)
        case .arrow:
            ArrowPanel(model: model)
        case .text:
            TextPanel(model: model)
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            if model.isCropping {
                cancelButton
                Spacer(minLength: 8)
                doneButton
            } else {
                backButton
                Spacer(minLength: 8)
                exportControl
            }
        }
        .frame(height: Theme.target)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .motion(.snappy(duration: 0.25), value: model.isCropping)
        // Every control is 44 points tall. Past this size its symbol would outgrow it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder private var railLeading: some View {
        if model.isCropping { cancelButton } else { backButton }
    }

    /// One export control: Copy is the big tap, and the chevron holds Share and Save to Photos. One capsule
    /// replaces the three controls the top right had (test feedback on build 36).
    private var exportControl: some View {
        let isRail = layout == .rail
        let stack = isRail ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return stack {
            Button {
                copy()
            } label: {
                HStack(spacing: 8) {
                    if isCopying {
                        ProgressView()
                            .tint(Theme.page)
                    } else {
                        Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    if !isRail { Text(didCopy ? "Copied" : "Copy") }
                }
                .font(Theme.title(.headline))
                .foregroundStyle(Theme.page)
                .padding(.horizontal, isRail ? 0 : 14)
                .frame(minWidth: isRail ? Theme.target : nil, minHeight: Theme.target)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .disabled(isCopying)
            .accessibilityLabel(didCopy ? "Copied" : "Copy")
            .accessibilityIdentifier("export.copy")

            Rectangle()
                .fill(Theme.page.opacity(0.28))
                .frame(width: isRail ? 24 : 1, height: isRail ? 1 : 24)

            Menu {
                shareLink
                Button(action: save) {
                    Label("Save to Photos", systemImage: "square.and.arrow.down")
                }
                .disabled(isSaving)
            } label: {
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.page)
                    .frame(width: isRail ? Theme.target : 34, height: isRail ? 32 : Theme.target)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Share or save")
            .accessibilityIdentifier("export.menu")
        }
        .background(Capsule().fill(Theme.ink))
        .shadow(color: .black.opacity(0.16), radius: 10, y: 5)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("export.group")
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder private var cancelButton: some View {
        if layout == .rail {
            Button {
                model.cancelCrop()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(IconButtonStyle(ground: .card))
            .accessibilityLabel("Cancel")
            .accessibilityIdentifier("mode.cancel")
        } else {
            Button {
                model.cancelCrop()
            } label: {
                Text("Cancel")
            }
            .buttonStyle(CapsuleButtonStyle(kind: .card))
            .accessibilityIdentifier("mode.cancel")
        }
    }

    @ViewBuilder private var doneButton: some View {
        if layout == .rail {
            Button(action: finishCrop) {
                Image(systemName: "checkmark")
            }
            .buttonStyle(IconButtonStyle(ground: .card, isOn: true))
            .accessibilityLabel("Done")
            .accessibilityIdentifier("mode.done")
        } else {
            Button(action: finishCrop) {
                Label("Done", systemImage: "checkmark")
            }
            .buttonStyle(CapsuleButtonStyle(kind: .ink))
            .accessibilityIdentifier("mode.done")
        }
    }

    private func finishCrop() {
        model.closeTray()
        successCount += 1
    }

    // MARK: Action row

    private var actionRow: some View {
        HStack(spacing: 8) {
            history(.horizontal)
            Spacer(minLength: 0)
            dockToggle
        }
        .frame(maxWidth: chrome.dockWidth)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        // Every control is a 44 point circle. Past this size its symbol would outgrow it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// The top bar and the action row as one column at the trailing edge, where the height is short: Copy, Share and
    /// Save at the top (Done in Crop), then Undo, Redo and Tools at the bottom. The keyboard can leave it less
    /// room than it needs, so it scrolls then instead of running off the top.
    private var actionRail: some View {
        ScrollView {
            VStack(spacing: 8) {
                if model.isCropping {
                    doneButton
                } else {
                    exportControl
                }
                Spacer(minLength: 0)
                history(.vertical)
                dockToggle
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            .frame(minHeight: railHeight)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .frame(width: 68)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            railHeight = $0
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var backButton: some View {
        Button(action: close) {
            Image(systemName: "chevron.backward")
        }
        .buttonStyle(IconButtonStyle(ground: .card))
        .accessibilityLabel("Back")
        .accessibilityIdentifier("editor.done")
    }

    private func history(_ axis: Axis) -> some View {
        let stack = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        return stack {
            historyButton("arrow.uturn.backward", label: "Undo", isEnabled: model.canUndo) { model.undo() }
                .accessibilityIdentifier("editor.undo")
            historyButton("arrow.uturn.forward", label: "Redo", isEnabled: model.canRedo) { model.redo() }
                .accessibilityIdentifier("editor.redo")
        }
        .floatingCard(Capsule())
    }

    private func historyButton(
        _ symbol: String, label: String, isEnabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
        }
        .buttonStyle(IconButtonStyle(ground: .clear))
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }

    @ViewBuilder private var dockToggle: some View {
        let isUp = dockIsShown
        let symbol = isUp ? "chevron.down" : "chevron.up"
        let isOff = !toolsEnabled || model.isCropping || model.isEditingText
        Group {
            if layout == .rail {
                Button {
                    toggleDock(isUp: isUp)
                } label: {
                    Image(systemName: symbol)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(IconButtonStyle(ground: .card))
            } else {
                Button {
                    toggleDock(isUp: isUp)
                } label: {
                    Label {
                        Text("Tools")
                    } icon: {
                        Image(systemName: symbol)
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                .buttonStyle(CapsuleButtonStyle(kind: .card))
            }
        }
        .disabled(isOff)
        // The label is the words on the button, so what is drawn is what is read; the value says which way it goes.
        .accessibilityLabel(layout == .rail ? (isUp ? "Hide tools" : "Show tools") : "Tools")
        .accessibilityValue(layout == .rail ? "" : (isUp ? "Shown" : "Hidden"))
        .accessibilityIdentifier(isUp ? "dock.fold" : "dock.expand")
    }

    private func toggleDock(isUp: Bool) {
        toast = nil
        if isUp {
            showsRecent = false
            model.foldDock()
        } else {
            model.showsDock = true
        }
    }

    /// Share writes Recent before it renders, and stays off while the look for private details runs, a box is being
    /// placed, or a mark is lifted. The preview while a mark is lifted leaves that mark out, so it is not the picture
    /// Share would send. Copy and Save wait inside their own save and `exportPNG`.
    private var shareLink: some View {
        let shot = ShotPNG(
            save: { [model] in await model.saveToRecents() },
            document: { [model] in model.document },
            render: { [model] document in try await model.pngData(of: document) },
            onExport: { [model] in model.trackExport(.share) },
            onKeepFailed: { [model] in model.noteShareNotKept() },
            onRenderFailed: { [model] error in model.noteShareFailed(error) })
        return ShareLink(item: shot, preview: sharePreview) {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(IconButtonStyle(ground: .clear))
        .disabled(model.isScanning || model.hasPendingScans || model.isPlacing || model.lift != nil)
        .accessibilityIdentifier("export.share")
    }

    private var sharePreview: SharePreview<Image, Never> {
        if model.lift == nil, let preview = model.preview {
            SharePreview("Screenshot", image: Image(decorative: preview, scale: 1))
        } else {
            SharePreview("Screenshot", image: Image(systemName: "photo"))
        }
    }

    /// Back goes straight to Home. Edits are kept in Recent first, so leaving never loses work. This holds in the
    /// share extension too, where Recent is the app's.
    private func close() {
        Task {
            if await model.keepEdits() || didFailToKeep { return finish() }
            // A full disk must not trap the user in the editor, and must not drop the edit without a word.
            didFailToKeep = true
            failureCount += 1
            show(
                Toast(
                    message: "Couldn't keep this edit. Tap back again to leave without it.",
                    symbol: "exclamationmark.triangle.fill"), for: .seconds(4))
        }
    }

    private func finish() {
        // Copy leaves by itself a second later. A Back tap in that second must not close the editor twice: in the
        // share extension that completes the request twice.
        guard model.trackClosed() else { return }
        onClose()
    }

    private func switchTo(_ edit: RecentEdit) {
        showsRecent = false
        guard edit.id != model.recentID, !isSwitching else { return }
        isSwitching = true
        Task {
            defer { isSwitching = false }
            switch await model.switched(to: edit.id) {
            case .opened(let next):
                model.trackClosed()
                Analytics.shared.track(.editorOpened(.recent))
                // The dock was up to show Recent, and stays up on the edit that opens in place.
                next.showsDock = true
                model = next
                // This view does not appear again for an edit that opens in place, so its words are read here.
                // Without this pass a tap on a word hides nothing there.
                if !EditorModel.isMemoryLow { Task { await next.readWords() } }
            case .notKept:
                failureCount += 1
                show(
                    Toast(
                        message: "Couldn't keep this edit, so it stays open.",
                        symbol: "exclamationmark.triangle.fill"))
            case .missing:
                failureCount += 1
                show(Toast(message: "This edit couldn't be opened.", symbol: "exclamationmark.triangle.fill"))
            }
        }
    }

    // MARK: Feedback

    @ViewBuilder private var copiedHUD: some View {
        if didCopy {
            CopiedHUD()
                .motionTransition(.scale(scale: 0.9).combined(with: .opacity))
        }
    }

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
                    PanelPillButton(title: "Join lines") { model.joinRecognizedLines() }
                        .accessibilityIdentifier("text.join")
                }
                if let link = copy.link, !SharedContainer.isExtension {
                    PanelPillButton(title: "Open link") { openURL(link) }
                        .accessibilityIdentifier("text.openLink")
                }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .floatingCard(Capsule())
            .padding(.top, noticeInset)
            .motionTransition(.move(edge: .top).combined(with: .opacity))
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
            .floatingCard(Capsule())
            .padding(.top, model.recognized == nil ? noticeInset : noticeInset + 56)
            // A notice has nothing to tap, so a touch on it reaches the image or the control under it.
            .allowsHitTesting(false)
            // A new toast replaces the old one whole, so a message never slides in apart from its card.
            .id(toast.id)
            .motionTransition(.move(edge: .top).combined(with: .opacity))
            .accessibilityIdentifier("toast")
        }
    }

    private func showDrawHintOnce() {
        // With a tool open a drag does something else, so the hint waits for the next edit.
        guard !didShowDrawHint, model.panel == nil else { return }
        didShowDrawHint = true
        show(Toast(message: EditorModel.gestureHint, symbol: "hand.draw"), for: .seconds(3))
    }

    private func showBackdropMarksHintOnce(for tool: EditorTool) {
        guard !didShowBackdropMarksHint, [.draw, .arrow, .text].contains(tool), model.document.backdrop != nil
        else { return }
        didShowBackdropMarksHint = true
        show(Toast(message: "You can draw on the backdrop too", symbol: "hand.draw"), for: .seconds(3))
    }

    /// A notice stays long enough to read: 1.8 seconds, or 0.06 seconds a character for a longer one, at most 6.
    private func show(_ next: Toast, for duration: Duration? = nil) {
        withAnimation(reduceMotion ? nil : .snappy) { toast = next }
        // A toast goes by itself and VoiceOver's focus is elsewhere, so it is read out.
        AccessibilityNotification.Announcement(next.message).post()
        let stay = duration ?? .seconds(min(max(1.8, Double(next.message.count) * 0.06), 6))
        Task {
            try? await Task.sleep(for: stay)
            if toast == next {
                withAnimation(reduceMotion ? nil : .snappy) { toast = nil }
            }
        }
    }

    // MARK: Actions

    private func copy() {
        guard !isCopying, !didCopy else { return }
        isCopying = true
        // The stack button can swap `model` while this waits. The copy stays with the edit it started with.
        let model = model
        Task {
            // Before the full-size render. In the share extension that render can end the process, and the edit
            // would never reach Recent.
            let kept = await model.saveToRecents()
            let png: Data
            do {
                png = try await model.exportPNG()
            } catch {
                isCopying = false
                exportFailed(.copy, error)
                return
            }
            UIPasteboard.general.setData(png, forPasteboardType: UTType.png.identifier)
            onCopy(png)
            // Home must not offer to paste this picture back. `changeCount` shows no paste prompt.
            SharedContainer.defaults.set(UIPasteboard.general.changeCount, forKey: SettingKey.ownCopyChangeCount)
            isCopying = false
            successCount += 1
            model.trackExport(.copy)
            withAnimation(.snappy) { didCopy = true }
            AccessibilityNotification.Announcement("Copied").post()
            let shown = ContinuousClock.now
            let defaults = SharedContainer.defaults
            var staysOpen = EditorModel.copyKeepsEditing(in: defaults)
            if !kept {
                // The PNG is on the clipboard, but the edit is not in Recent. Say so and stay open,
                // as Back does, so the user can try again or leave knowingly.
                failureCount += 1
                show(
                    Toast(
                        message: "Copied, but couldn't keep this edit. Tap back to leave without it.",
                        symbol: "exclamationmark.triangle.fill"), for: .seconds(4))
                staysOpen = true
            }
            if EditorModel.copySavesToPhotos(in: defaults) {
                // A save that did not happen must be seen, so the editor stays open under its message.
                let message = "Copied, but couldn't save to Photos."
                if !didSave(await PhotoLibrary.add(png), failureMessage: message) { staysOpen = true }
            }
            // A UI test that must see the check asks for a longer hold (`-copiedHold`).
            let hold = ProcessInfo.processInfo.arguments.contains("-copiedHold") ? 4000 : 1000
            let remaining = Duration.milliseconds(hold) - shown.duration(to: .now)
            if remaining > .zero { try? await Task.sleep(for: remaining) }
            if staysOpen {
                withAnimation(.snappy) { didCopy = false }
            } else {
                finish()
            }
        }
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        let model = model
        Task {
            // Before the full-size render, so a share extension ended during the export still leaves the edit.
            let kept = await model.saveToRecents()
            let png: Data
            do {
                png = try await model.exportPNG()
            } catch {
                isSaving = false
                exportFailed(.save, error)
                return
            }
            let result = await PhotoLibrary.add(png)
            isSaving = false
            if didSave(result, failureMessage: "Couldn't save. Try again.") {
                successCount += 1
                model.trackExport(.save)
                if kept {
                    show(Toast(message: "Saved to Photos", symbol: "checkmark.circle.fill", isSuccess: true))
                } else {
                    failureCount += 1
                    show(
                        Toast(
                            message: "Saved to Photos, but couldn't keep this edit.",
                            symbol: "exclamationmark.triangle.fill"))
                }
            }
        }
    }

    private func didSave(_ result: SaveResult, failureMessage: String) -> Bool {
        switch result {
        case .saved:
            return true
        case .photosDenied:
            failureCount += 1
            isPhotosAccessDenied = true
            Analytics.shared.track(.exportFailed(.save, reason: .photosDenied))
        case .saveFailed:
            failureCount += 1
            Analytics.shared.track(.exportFailed(.save, reason: .saveFailed))
            show(Toast(message: failureMessage, symbol: "exclamationmark.triangle.fill"))
        }
        return false
    }

    /// Nothing is exported when the render throws, so hidden pixels never leave the app. The message names the cause.
    private func exportFailed(_ method: ExportMethod, _ error: Error) {
        let cause = error as? ExportError ?? ExportError(error)
        failureCount += 1
        Analytics.shared.track(.exportFailed(method, reason: cause == .redactionFailed ? .redaction : .render))
        show(Toast(message: cause.message, symbol: "exclamationmark.triangle.fill"))
    }
}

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
        .floatingCard(RoundedRectangle(cornerRadius: 36, style: .continuous))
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
