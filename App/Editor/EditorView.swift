import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The editor sits on the same warm page as Home: Back on the left, export on the right, and one compact bottom bar
/// with the six tools and Copy. A drag on the image hides an area. Hold a word to copy it.
struct EditorView: View {
    @State private var model: EditorModel
    @State private var toast: Toast?
    @State private var isPhotosAccessDenied = false
    @State private var isCopying = false
    @State private var isSaving = false
    @State private var didCopy = false
    @State private var showsStack = false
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
    /// The text size as a multiplier, so the sheets and the bar keep up with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    @ScaledMetric(relativeTo: .body) private var stackSheetHeight: CGFloat = 236
    @AppStorage(SettingKey.drawHint, store: SharedContainer.defaults) private var didShowDrawHint = false
    @AppStorage(SettingKey.backdropMarksHint, store: SharedContainer.defaults) private var didShowBackdropMarksHint =
        false
    /// The bar's width, which decides whether the tools show their names and Copy its word.
    @State private var barWidth: CGFloat = 0
    /// The top bar's height, so a notice sits right under it at any text size.
    @State private var topBarHeight: CGFloat = 52
    /// The height the left column has on a phone on its side. The keyboard can make it shorter than the column.
    @State private var railHeight: CGFloat = 0
    @Environment(\.layoutStyle) private var layout
    private let onClose: () -> Void
    /// A new screenshot has its private details hidden when it opens. A Recent edit opens exactly as it was left.
    private let hidesPrivateDetailsOnOpen: Bool

    /// The model is built once by whoever opens the shot (`OpenedShot`, the share extension). Building it here would
    /// run its init again on every pass of the parent's body, and each run decodes settings and can start a render.
    init(model: EditorModel, hidesPrivateDetailsOnOpen: Bool, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onClose = onClose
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
            .overlay(alignment: noticeAlignment) { toastView }
            .overlay(alignment: noticeAlignment) { textResultBar }
            .onChange(of: model.notice) { _, notice in
                if let notice { show(Toast(message: notice.message, symbol: "info.circle.fill")) }
            }
            .onChange(of: model.panel) { _, panel in
                // A toast written for the bare editor, such as the first-run hint, is wrong over a tool.
                // Beside the image, a tool takes the stack's place.
                if panel != nil {
                    toast = nil
                    showsStack = false
                    showsLayout = false
                }
                if let panel { showBackdropMarksHintOnce(for: panel) }
            }
            .onChange(of: showsStack) { _, shows in
                // The first-run hint is about the image, which the stack covers.
                if shows { toast = nil }
            }
            .onChange(of: isPhotosAccessDenied) { _, denied in
                // An alert cannot show while a tool's sheet is up. Close it, then ask again.
                guard denied, model.panel != nil else { return }
                model.panel = nil
                isPhotosAccessDenied = false
                Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    isPhotosAccessDenied = true
                }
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
                // Another image can take the editor's place, for instance one sent by a shortcut.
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
            }
            .motion(.snappy, value: model.panel)
            .motion(.snappy, value: coach)
            .motion(.snappy, value: model.selection)
            .sheet(item: sheetPanel) { slot in
                panel(for: slot.tool)
                    .foregroundStyle(Theme.ink)
                    .presentationDetents([.height(slot.tool.panelHeight(scale: textScale))])
                    .presentationBackgroundInteraction(
                        .enabled(upThrough: .height(slot.tool.panelHeight(scale: textScale)))
                    )
                    .presentationBackground(Theme.page)
                    .presentationDragIndicator(.visible)
                    .tint(Theme.ink)
            }
            .sheet(isPresented: sheetStack) {
                recentStack
                    .foregroundStyle(Theme.ink)
                    .presentationDetents([.height(min(stackSheetHeight, 360))])
                    .presentationBackground(Theme.page)
                    .presentationDragIndicator(.visible)
                    .tint(Theme.ink)
            }
            .foregroundStyle(Theme.ink)
            .tint(Theme.ink)
            .sensoryFeedback(.success, trigger: successCount)
            .sensoryFeedback(.error, trigger: failureCount)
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

    /// The image with its controls around it, arranged for the space there is (`LayoutStyle`).
    @ViewBuilder private var arranged: some View {
        let canvas = EditorCanvas(model: model).id(ObjectIdentifier(model))
        switch layout {
        case .stacked:
            canvas
                .overlay(alignment: .bottom) { sizeLabel.padding(.bottom, 4) }
                .safeAreaInset(edge: .top, spacing: 0) { topBar }
                .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        case .rail:
            canvas
                .overlay(alignment: .bottom) {
                    // A notice takes the bottom edge here, so the size steps aside for it.
                    sizeLabel.padding(.bottom, 4).opacity(toast == nil && model.recognized == nil ? 1 : 0)
                }
                .safeAreaInset(edge: .leading, spacing: 0) { controlRail }
                .safeAreaInset(edge: .trailing, spacing: 0) {
                    if hasSideContent {
                        sidePanel
                    } else {
                        HStack(spacing: 0) {
                            if showsStrip {
                                VStack(spacing: 8) {
                                    if showsLayout { LayoutControls(model: model, axis: .vertical) }
                                    ImageStrip(model: model, showsLayout: $showsLayout, axis: .vertical)
                                }
                                .frame(maxHeight: .infinity)
                                .padding(.leading, 8)
                            }
                            toolRail
                        }
                    }
                }
        case .wide:
            canvas
                .overlay(alignment: .bottom) { sizeLabel.padding(.bottom, 4) }
                .safeAreaInset(edge: .top, spacing: 0) { topBar }
                .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
                .safeAreaInset(edge: .trailing, spacing: 0) { sidePanel }
        }
    }

    /// The open tool's sheet, only where panels do not open beside the image. Turning the phone moves an open panel
    /// between the sheet and the column, so the sheet closing for that reason leaves the tool open. While a note's
    /// words are typed on the canvas the sheet steps aside, so the picture keeps the room above the keyboard, and the
    /// tool stays open.
    private var sheetPanel: Binding<SheetSlot?> {
        Binding(
            get: { layout.panelsBeside || model.isEditingText ? nil : model.panel.map(SheetSlot.init) },
            set: { if !layout.panelsBeside, !model.isEditingText { model.panel = $0?.tool } })
    }

    private var sheetStack: Binding<Bool> {
        Binding(
            get: { showsStack && !layout.panelsBeside },
            set: { if !layout.panelsBeside { showsStack = $0 } })
    }

    private var hasSideContent: Bool { model.panel != nil || showsStack }

    /// A tool's panel, or the stack of recent edits, in a column beside the image on `Theme.page`, like a sheet
    /// docked to the side.
    @ViewBuilder private var sidePanel: some View {
        if hasSideContent {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
            Group {
                if let tool = model.panel {
                    panel(for: tool)
                } else {
                    recentStack
                }
            }
            .frame(width: LayoutStyle.panelWidth)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.page, in: shape)
            .clipShape(shape)
            .overlay { shape.stroke(Theme.hairline, lineWidth: 1) }
            .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
            .padding(8)
            .motionTransition(.move(edge: .trailing).combined(with: .opacity))
        }
    }

    private var recentStack: some View {
        RecentStackSheet(
            edits: model.recentEdits, currentID: model.recentID, onPick: switchTo,
            onDone: { showsStack = false }
        )
    }

    /// Notices sit under the top bar. On a phone on its side the controls are at the sides and the top of the image
    /// is the screenshot's title, so they come in from the bottom edge instead.
    private var noticeEdge: Edge { layout == .rail ? .bottom : .top }
    private var noticeAlignment: Alignment { layout == .rail ? .bottom : .top }
    private var noticeInset: CGFloat { layout == .rail ? 8 : topBarHeight + 8 }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            backButton

            if model.hasOtherRecentEdits { stackButton }
            if model.document.images.count == 1, model.canAddImages { addImagesButton }

            history(.horizontal)

            Spacer(minLength: 0)

            exportMenu
                .accessibilityLabel("Share, save or copy")
                .accessibilityIdentifier("export.share")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        // Every control is a 44 point circle. Past this size its symbol would outgrow it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            topBarHeight = $0
        }
    }

    /// The top bar's controls in a column, where the height is short. The keyboard can leave it less room than it
    /// needs, so it scrolls then instead of running off the top.
    private var controlRail: some View {
        ScrollView {
            VStack(spacing: 8) {
                backButton
                if model.hasOtherRecentEdits { stackButton }
                if model.document.images.count == 1, model.canAddImages { addImagesButton }
                history(.vertical)
                Spacer(minLength: 0)
                exportMenu
                    .accessibilityLabel("Share, save or copy")
                    .accessibilityIdentifier("export.share")
            }
            .padding(.leading, 8)
            .padding(.vertical, 8)
            // Export sits at the bottom whenever the column fits.
            .frame(minHeight: railHeight)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .frame(width: Theme.target + 8)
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
                .font(.body.weight(.bold))
                .frame(width: 44, height: 44)
                .floatingCard(Circle())
                .contentShape(.circle)
        }
        .buttonStyle(PressScaleButtonStyle())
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

    /// Jumps to another recent edit without going back to Home. It shows only when there is one to jump to.
    private var stackButton: some View {
        Button {
            // One sheet at a time: an open tool closes before the stack shows.
            model.panel = nil
            Task {
                await model.reloadRecentEdits()
                showsStack = true
            }
        } label: {
            Image(systemName: "square.stack")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .floatingCard(Circle())
                .contentShape(.circle)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel("Recent edits")
        .accessibilityIdentifier("editor.stack")
    }

    /// With one screenshot, "+" beside the stack adds more. With two or more the strip takes its place.
    private var addImagesButton: some View {
        AddImagesButton(model: model, symbol: "photo.badge.plus", isPlain: true)
            .floatingCard(Circle())
            .accessibilityIdentifier("editor.addImages")
    }

    /// The strip shows with two or more screenshots while no tool is open. The share extension edits one.
    private var showsStrip: Bool { model.document.images.count > 1 && model.panel == nil && !model.isEditingText }

    private var sizeLabel: some View {
        let size = model.outputSize
        return Text(verbatim: "\(size.width) × \(size.height)")
            .font(.caption2.weight(.medium).monospacedDigit())
            .foregroundStyle(Theme.ink.opacity(Theme.mutedOpacity))
            .contentTransition(.numericText())
            .motion(.snappy, value: size)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            // A zoomed picture can run under the label, so it keeps a ground of its own.
            .background(Theme.page.opacity(0.85), in: .capsule)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .allowsHitTesting(false)
            .accessibilityLabel(Text(verbatim: "Output size \(size.width) by \(size.height) pixels"))
            .accessibilityIdentifier("editor.size")
    }

    /// Done goes straight back. Edits are kept in Recent first, so leaving never loses work. This holds in the share
    /// extension too, where Recent is the app's.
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

    /// Every way out of the editor ends here, so each edit reports how it ended.
    private func finish() {
        // Copy leaves by itself a second later. A Back tap in that second must not close the editor twice: in the
        // share extension that completes the request twice.
        guard model.trackClosed() else { return }
        onClose()
    }

    /// Keeps this edit in Recent when it has changes, then opens the chosen one in place. Loading runs in the store, off
    /// the main thread, as Home's does.
    private func switchTo(_ edit: RecentEdit) {
        showsStack = false
        guard edit.id != model.recentID, !isSwitching else { return }
        isSwitching = true
        Task {
            defer { isSwitching = false }
            if let next = await model.switched(to: edit.id) {
                model.trackClosed()
                Analytics.shared.track(.editorOpened(.recent))
                model = next
            } else {
                failureCount += 1
                show(Toast(message: "This edit couldn't be opened.", symbol: "exclamationmark.triangle.fill"))
            }
        }
    }

    private func historyButton(
        _ symbol: String, label: String, isEnabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: Theme.target, height: Theme.target)
                .contentShape(.rect)
                .opacity(isEnabled ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }

    private var exportMenu: some View {
        Menu {
            // Share settles the edit before it renders, and stays off while the look for private details runs or a box
            // is being placed, since the edit does not have them hidden yet. Copy and Save wait inside `exportPNG`.
            let shot = ShotPNG(
                settledDocument: { [model] in await model.settledDocument() },
                render: { [model] document in try await model.pngData(of: document) },
                onExport: { [model] in model.trackExport(.share) })
            ShareLink(item: shot, preview: sharePreview) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            .disabled(model.isScanning || model.hasPendingScans || model.isPlacing)
            Button("Save to Photos", systemImage: "square.and.arrow.down") { save() }
                .accessibilityIdentifier("export.save")
            Button("Copy", systemImage: "doc.on.doc") { copy() }
        } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .floatingCard(Circle())
                .contentShape(.circle)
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

    /// One compact card: the six tools, each a symbol over its name, and Copy at the trailing end. A box picked on the
    /// image gets its own bar next to it, from the canvas. Adding a box and finding private details live in the Hide
    /// panel. While a note's words are typed on the canvas, a slim bar with Done takes the bar's place and rides above
    /// the keyboard, so the picture keeps the rest of the room. On iPad the bar stays while a panel is open, so a tap
    /// on another tool swaps the panel.
    @ViewBuilder private var bottomBar: some View {
        if model.isEditingText, !layout.panelsBeside {
            NoteTypingBar {
                model.finishEditingText()
                // Done shows the note with its bar, where it is styled.
                model.panel = nil
            }
            .padding(8)
            .frame(maxWidth: LayoutStyle.barWidth)
            .floatingCard(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .motionTransition(.move(edge: .bottom).combined(with: .opacity))
        } else if model.panel == nil || layout == .wide {
            VStack(spacing: 8) {
                if showsLayout, showsStrip { LayoutControls(model: model) }
                if showsStrip { ImageStrip(model: model, showsLayout: $showsLayout) }
                toolBar
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .motionTransition(.move(edge: .bottom).combined(with: .opacity))
        } else if let panel = model.panel {
            Color.clear
                .frame(height: panel.panelHeight(scale: textScale))
        }
    }

    /// The bar is a little taller at the accessibility text sizes, where the tools show larger symbols and no names.
    private var barHeight: CGFloat { dynamicTypeSize.isAccessibilitySize ? 64 : 56 }
    /// The names fit from a 324 point bar (an iPhone SE), Copy's word from 388 points (a Plus or Pro Max phone).
    private var showsToolLabels: Bool { barWidth >= 324 && !dynamicTypeSize.isAccessibilitySize }
    private var showsCopyWord: Bool { barWidth >= 388 && !dynamicTypeSize.isAccessibilitySize }
    /// A tap during Copy's "Copied" or while another edit opens would open a panel over the way out.
    private var toolsEnabled: Bool { !(isCopying || didCopy || isSwitching) }

    /// The tools and Copy in one card. The bar's measured width decides the names and Copy's word: the tools share
    /// the width, so a ViewThatFits would always pick the word, and with the tools inside one SwiftUI's async
    /// renderer ran their main-actor ForEach off the main thread and the app trapped on iPad.
    private var toolBar: some View {
        HStack(spacing: 4) {
            EditorTools(model: model, coach: $coach, showsLabels: showsToolLabels, isEnabled: toolsEnabled)
            copyButton(showsWord: showsCopyWord, side: dynamicTypeSize.isAccessibilitySize ? 52 : Theme.target)
                .layoutPriority(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .frame(minHeight: barHeight)
        .frame(maxWidth: LayoutStyle.barWidth)
        .floatingCard(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            barWidth = $0
        }
    }

    /// The bar's tools and Copy in a column, where the height is short. The symbols stand alone, and a hold names
    /// them.
    private var toolRail: some View {
        VStack(spacing: 8) {
            EditorTools(model: model, coach: $coach, axis: .vertical, showsLabels: false, isEnabled: toolsEnabled)
                .padding(.vertical, 6)
                .frame(width: 56)
                .floatingCard(RoundedRectangle(cornerRadius: 26, style: .continuous))
            copyButton(showsWord: false)
        }
        .frame(maxHeight: .infinity)
        .padding(.horizontal, 8)
        .motionTransition(.move(edge: .trailing).combined(with: .opacity))
    }

    /// Copy is the fastest way out: it renders at full resolution, so it shows progress and ignores repeat taps.
    private func copyButton(showsWord: Bool, side: CGFloat = Theme.target) -> some View {
        Button {
            copy()
        } label: {
            HStack(spacing: 6) {
                if isCopying {
                    ProgressView()
                        .tint(Theme.page)
                } else {
                    Image(systemName: didCopy ? "checkmark" : "doc.on.doc.fill")
                        .contentTransition(.symbolEffect(.replace))
                }
                // Where the text is huge the bar has no room for the word, so the symbol stands for it.
                if showsWord, !dynamicTypeSize.isAccessibilitySize { Text(didCopy ? "Copied" : "Copy") }
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Theme.page)
            .padding(.horizontal, showsWord ? 14 : 0)
            .frame(minWidth: side, minHeight: side)
            .background(Theme.ink, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(isCopying)
        .accessibilityLabel(didCopy ? "Copied" : "Copy")
        .accessibilityIdentifier("export.copy")
    }

    @ViewBuilder private func panel(for tool: EditorTool) -> some View {
        switch tool {
        case .backdrop:
            BackdropPanel(model: model) { message, symbol in show(Toast(message: message, symbol: symbol)) }
        case .crop:
            CropPanel(model: model)
        case .redact:
            RedactPanel(model: model, onCopy: copy)
        case .draw:
            DrawPanel(model: model)
        case .arrow:
            ArrowPanel(model: model)
        case .text:
            TextPanel(model: model)
        }
    }

    // MARK: Feedback

    @ViewBuilder private var copiedHUD: some View {
        if didCopy {
            CopiedHUD()
                .motionTransition(.scale(scale: 0.9).combined(with: .opacity))
        }
    }

    /// What a hold on the image read. The text is already on the clipboard. The bar offers what to do with it next.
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
            .padding(Edge.Set(noticeEdge), noticeInset)
            .motionTransition(.move(edge: noticeEdge).combined(with: .opacity))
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
            .padding(Edge.Set(noticeEdge), model.recognized == nil ? noticeInset : noticeInset + 56)
            // A notice has nothing to tap, so a touch on it reaches the image or the control under it.
            .allowsHitTesting(false)
            // A new toast replaces the old one whole, so a message never slides in apart from its card.
            .id(toast.id)
            .motionTransition(.move(edge: noticeEdge).combined(with: .opacity))
            .accessibilityIdentifier("toast")
        }
    }

    /// The first time the editor opens, it says that a drag on the image hides an area.
    private func showDrawHintOnce() {
        // With a tool open a drag does something else, so the hint waits for the next edit.
        guard !didShowDrawHint, model.panel == nil else { return }
        didShowDrawHint = true
        show(Toast(message: "Drag on the image to hide something", symbol: "hand.draw"), for: .seconds(3))
    }

    /// The first time Draw, Arrow or Text opens over a backdrop, the editor says that marks can go on it too.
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
            let png: Data
            do {
                png = try await model.exportPNG()
            } catch {
                isCopying = false
                exportFailed(.copy, error)
                return
            }
            UIPasteboard.general.setData(png, forPasteboardType: UTType.png.identifier)
            // Home must not offer to paste this picture back. `changeCount` shows no paste prompt.
            SharedContainer.defaults.set(UIPasteboard.general.changeCount, forKey: SettingKey.ownCopyChangeCount)
            isCopying = false
            successCount += 1
            model.trackExport(.copy)
            withAnimation(.snappy) { didCopy = true }
            AccessibilityNotification.Announcement("Copied").post()
            let shown = ContinuousClock.now
            let kept = await model.saveToRecents()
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
            let remaining = Duration.milliseconds(1000) - shown.duration(to: .now)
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
            let png: Data
            do {
                png = try await model.exportPNG()
            } catch {
                isSaving = false
                exportFailed(.save, error)
                return
            }
            let result = await PhotoLibrary.add(png)
            if result == .saved { await model.saveToRecents() }
            isSaving = false
            if didSave(result, failureMessage: "Couldn't save. Try again.") {
                successCount += 1
                model.trackExport(.save)
                show(Toast(message: "Saved to Photos", symbol: "checkmark.circle.fill", isSuccess: true))
            }
        }
    }

    /// Whether the save to Photos worked. When it did not, it reports why: the Photos access alert, or a notice.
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

/// The editor's stack of recent edits: thumbnails newest first, the open one outlined in the accent.
private struct RecentStackSheet: View {
    let edits: [RecentEdit]
    let currentID: UUID?
    let onPick: (RecentEdit) -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelHeader(title: Theme.headline("Recent ", bold: "edits")) {
                PanelDoneButton(action: onDone)
            }
            ScrollView(.horizontal) {
                HStack(spacing: Theme.Space.gap) {
                    ForEach(Array(edits.enumerated()), id: \.element.id) { index, edit in
                        Button {
                            onPick(edit)
                        } label: {
                            RecentTile(recent: edit, isCurrent: edit.id == currentID)
                                .frame(width: 92)
                        }
                        .buttonStyle(PressScaleButtonStyle())
                        .accessibilityLabel(
                            edit.id == currentID
                                ? "Open edit"
                                : "Recent edit, \(edit.updatedAt.formatted(.relative(presentation: .named)))"
                        )
                        .accessibilityAddTraits(edit.id == currentID ? .isSelected : [])
                        .accessibilityIdentifier("stack.\(index)")
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.top, 20)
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

/// The open tool's sheet. Its identity stays the same while the tool in it changes, so a tap on an arrow in Draw
/// swaps the panel inside the sheet instead of closing it.
private struct SheetSlot: Identifiable {
    let tool: EditorTool
    var id: Int { 0 }
}

private struct Toast: Equatable {
    let id = UUID()
    let message: String
    let symbol: String
    var isSuccess = false
}
