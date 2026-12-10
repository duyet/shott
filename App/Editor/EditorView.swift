import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The editor sits on the same warm page as Home (docs/design/one-thumb.md, "Interaction v2"). The picture has the
/// room. Above it is the top bar: Back on the left, and Share, Save and the coral Copy on the right; while Crop is
/// open it is Cancel and Done. Under it is the action row: Undo, Redo, Tools and More. Tools, or a tap on bare
/// picture, brings up the dock, a solid card over the lower part of the picture with a two-row tray above the six
/// tools, and folds it away again. A tap on a word hides it, a drag hides an area, a tap on the backdrop opens
/// Backdrop, and a hold opens a menu. Nothing opens as a sheet.
struct EditorView: View {
    @State private var model: EditorModel
    @State private var toast: Toast?
    @State private var isPhotosAccessDenied = false
    @State private var isCopying = false
    @State private var isSaving = false
    @State private var didCopy = false
    /// The tray shows More's actions, or the recent edits, in place of a tool's options.
    @State private var extra: ExtraTray?
    /// Whether the dock was up before More opened, so closing More leaves it as it was.
    @State private var dockWasShown = false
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
    /// The text size as a multiplier. The tray is a little taller with larger text.
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    @AppStorage(SettingKey.drawHint, store: SharedContainer.defaults) private var didShowDrawHint = false
    @AppStorage(SettingKey.backdropMarksHint, store: SharedContainer.defaults) private var didShowBackdropMarksHint =
        false
    /// The dock's width, which decides whether the tools show their names.
    @State private var barWidth: CGFloat = 0
    /// How much of the canvas the dock covers from the bottom while it is up.
    @State private var dockCover: CGFloat = TrayMetrics.height + 70
    /// The height the action column has on a phone on its side. The keyboard can make it shorter than the column.
    @State private var railHeight: CGFloat = 0
    @Environment(\.layoutStyle) private var layout
    private let onClose: () -> Void
    /// Gets each copied PNG. Home passes `FilmFixture.keepExport`, which writes it out only for the film's UI test.
    private let onCopy: (Data) -> Void
    /// A new screenshot has its private details hidden when it opens. A Recent edit opens exactly as it was left.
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
                // A tool's options, or those of what was just picked, take the tray from More.
                if tool != nil { extra = nil }
            }
            .onChange(of: model.showsDock) { _, shows in
                // A tap on bare picture folds the dock away, More's tray with it.
                if !shows { extra = nil }
            }
            .onAppear {
                // UI tests drive the tools, so they open with the dock up. `-dockAtRest` keeps it folded, as it is
                // for everyone else.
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
                // A reopened edit, or a new one with auto-hide off, has had no look. Its words are read once, so a tap
                // on a word hides it there too. Nothing is hidden by this.
                if !EditorModel.isMemoryLow { await model.readWords() }
            }
            .motion(.snappy, value: model.panel)
            .motion(.snappy, value: coach)
            .motion(.snappy, value: model.selection)
            .motion(.snappy, value: dockIsShown)
            .motion(.snappy, value: extra)
            .foregroundStyle(Theme.ink)
            .tint(Theme.ink)
            .sensoryFeedback(.success, trigger: successCount)
            .sensoryFeedback(.error, trigger: failureCount)
            // A tap that hides a word answers with a light tap.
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

    /// The picture fills the screen above the action row (beside it on a phone on its side) and keeps that frame from
    /// open to Copy. The dock comes up over its lower part and changes no layout under it; the canvas pans what is
    /// picked out from under the dock (`EditorCanvas.cover`).
    @ViewBuilder private var arranged: some View {
        let canvas = EditorCanvas(model: model, cover: dockIsShown ? dockCover : 0).id(ObjectIdentifier(model))
            .overlay(alignment: .top) {
                // A notice takes the top edge, so the size steps aside for it.
                OutputSizeLabel(size: model.outputSize)
                    .padding(.top, 2)
                    .opacity(toast == nil && model.recognized == nil ? 1 : 0)
            }
        switch layout {
        case .stacked, .wide:
            canvas
                .overlay(alignment: .bottom) { dock }
                .safeAreaInset(edge: .top, spacing: 0) { topBar }
                .safeAreaInset(edge: .bottom, spacing: 0) { actionRow }
        case .rail:
            canvas
                .overlay(alignment: .bottomTrailing) { dock }
                .overlay(alignment: .topLeading) { railLeading.padding(8) }
                .safeAreaInset(edge: .trailing, spacing: 0) { actionRail }
        }
    }

    /// The top bar: a 44 point row and its padding.
    private static let topBarHeight: CGFloat = 54

    /// Notices sit at the top of the picture, under the output size.
    private var noticeInset: CGFloat { layout == .rail ? 28 : 28 + Self.topBarHeight }

    // MARK: Dock

    /// The tray More opens from the action row.
    private enum ExtraTray: Equatable {
        case more, recent
    }

    /// The dock is up when it was asked for with a tap on bare picture, while a tool is open, while a box, a line,
    /// an arrow or a note is picked, and while More is open.
    private var dockIsShown: Bool { model.dockIsShown || extra != nil }

    /// The tray is two rows at the standard text sizes and a little taller with larger text, where it shows about one
    /// row and scrolls to the rest.
    private var trayHeight: CGFloat { TrayMetrics.height * min(max(textScale, 1), 1.3) }

    /// The layout card opens from the strip in the tray, above the dock.
    private var showsLayoutCard: Bool {
        showsLayout && model.trayTool == nil && extra == nil && model.document.images.count > 1
    }

    /// The tray and the six tools: one card under the picture, 440 points wide at most. On a phone on its side the
    /// tools run down the trailing edge with the tray beside them. While a note's words are typed the tools step
    /// aside, so the picture keeps more of the room above the keyboard.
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
            .motionTransition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// The part of the dock that lies over the bottom of the picture, measured for the canvas.
    private func coveringColumn(@ViewBuilder card: () -> some View) -> some View {
        VStack(spacing: 8) {
            if showsLayoutCard {
                LayoutControls(model: model)
                    .motionTransition(.move(edge: .bottom).combined(with: .opacity))
            }
            card()
        }
        .motion(.snappy, value: showsLayoutCard)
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
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("editor.tray")
    }

    /// What the tray holds: More's actions or the recent edits, else the options of the open tool or of what is
    /// picked, else the tray at rest.
    @ViewBuilder private var trayContent: some View {
        switch extra {
        case .more?:
            MoreTray(model: model) { extra = .recent }
        case .recent?:
            RecentTray(edits: model.recentEdits, currentID: model.recentID, onPick: switchTo)
        case nil:
            if let tool = model.trayTool {
                panel(for: tool)
            } else {
                ReadyTray(model: model, showsLayout: $showsLayout)
            }
        }
    }

    /// The names fit from a 324 point dock (an iPhone SE).
    private var showsToolLabels: Bool { barWidth >= 324 && !dynamicTypeSize.isAccessibilitySize }
    /// A tap during Copy's "Copied" or while another edit opens would open a tool over the way out.
    private var toolsEnabled: Bool { !(isCopying || didCopy || isSwitching) }

    /// The tray over the six tools, in one card. The card's measured width decides the names: the tools share the
    /// width, so a ViewThatFits would always pick the names, and with the tools inside one SwiftUI's async renderer
    /// ran their main-actor ForEach off the main thread and the app trapped on iPad.
    private var dockCard: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return VStack(spacing: 0) {
            tray
            if !model.isEditingText {
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(height: 1)
                EditorTools(model: model, coach: $coach, showsLabels: showsToolLabels, isEnabled: toolsEnabled)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 3)
            }
        }
        .frame(maxWidth: LayoutStyle.barWidth)
        .clipShape(shape)
        .floatingCard(shape)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            barWidth = $0
        }
    }

    /// The tray alone in a card, beside the tools on a phone on its side.
    private var trayCard: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return
            tray
            .frame(width: LayoutStyle.trayWidth)
            .clipShape(shape)
            .floatingCard(shape)
    }

    /// The tools in a column, where the height is short. The symbols stand alone, and a hold names them.
    private var toolRail: some View {
        EditorTools(model: model, coach: $coach, axis: .vertical, showsLabels: false, isEnabled: toolsEnabled)
            .padding(.vertical, 6)
            .frame(width: 56)
            .floatingCard(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    /// A tool's options, as the rows of the tray.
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

    /// Always on screen, above the picture: Back on the left and the ways out on the right, Share and Save beside the
    /// coral Copy. While Crop is open it is Cancel and Done instead, so there is never doubt how to leave the mode.
    private var topBar: some View {
        HStack(spacing: 8) {
            if model.isCropping {
                cancelButton
                Spacer(minLength: 8)
                doneButton
            } else {
                backButton
                Spacer(minLength: 8)
                exportPair(.horizontal)
                copyButton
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

    /// On a phone on its side Back, or Cancel in Crop, sits on the picture's top left corner.
    @ViewBuilder private var railLeading: some View {
        if model.isCropping { cancelButton } else { backButton }
    }

    /// Share and Save to Photos in one card, beside Copy: every way out of the editor in one place.
    private func exportPair(_ axis: Axis) -> some View {
        let stack = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        return stack {
            shareLink
            Button(action: save) {
                Image(systemName: "square.and.arrow.down")
            }
            .buttonStyle(IconButtonStyle(ground: .clear))
            .disabled(isSaving)
            .accessibilityLabel("Save to Photos")
            .accessibilityIdentifier("export.save")
        }
        .floatingCard(Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("export.group")
    }

    /// Cancel in Crop puts the crop and the turn back as they were when Crop opened.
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

    /// Done in Crop keeps the crop and goes back to the dock at rest, with a light tap.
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

    /// Always on screen, under the picture and in reach of the thumb: Undo and Redo, Tools, which shows the dock and
    /// folds it away, and More. It rides above the keyboard.
    private var actionRow: some View {
        HStack(spacing: 8) {
            history(.horizontal)
            Spacer(minLength: 0)
            dockToggle
            Spacer(minLength: 0)
            moreButton
        }
        .frame(maxWidth: LayoutStyle.barWidth)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        // Every control is a 44 point circle. Past this size its symbol would outgrow it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// The top bar and the action row as one column at the trailing edge, where the height is short: Copy, Share and
    /// Save at the top (Done in Crop), then Undo, Redo, More and Tools at the bottom. The keyboard can leave it less
    /// room than it needs, so it scrolls then instead of running off the top.
    private var actionRail: some View {
        ScrollView {
            VStack(spacing: 8) {
                if model.isCropping {
                    doneButton
                } else {
                    copyButton
                    exportPair(.vertical)
                }
                Spacer(minLength: 0)
                history(.vertical)
                moreButton
                dockToggle
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            // The ways out sit at the top and the rest at the bottom whenever the column fits.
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

    /// Shows the dock, or folds it away with the tool that is open: one button under the dock, so there is always a
    /// visible way to the tools. A tap on bare picture does the same.
    @ViewBuilder private var dockToggle: some View {
        let isUp = dockIsShown
        let symbol = isUp ? "chevron.down" : "chevron.up"
        // Crop ends with Cancel or Done, and typing with its own button on the tray.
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
            extra = nil
            model.foldDock()
        } else {
            model.showsDock = true
        }
    }

    /// More swaps the tray for Add a screenshot and Recent edits. A second tap puts the tray back, and the dock as
    /// it was.
    private var moreButton: some View {
        let isOn = extra != nil
        return Button(action: toggleMore) {
            Image(systemName: "ellipsis")
        }
        .buttonStyle(IconButtonStyle(ground: .card, isOn: isOn))
        .disabled(!toolsEnabled)
        .accessibilityLabel("More")
        .accessibilityHint("Add a screenshot and recent edits")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("editor.more")
    }

    private func toggleMore() {
        if extra != nil {
            extra = nil
            model.showsDock = dockWasShown
            return
        }
        dockWasShown = model.showsDock
        model.closeTray()
        model.showsDock = true
        toast = nil
        extra = .more
        // The Recent button shows only when there is another edit to jump to.
        Task { await model.reloadRecentEdits() }
    }

    /// Copy is the fastest way out and the one coral control, at the top right: it renders at full resolution, so it
    /// shows progress and ignores repeat taps. On a phone on its side it is a round button with the symbol alone.
    private var copyButton: some View {
        let isRound = layout == .rail
        return Button {
            copy()
        } label: {
            HStack(spacing: 8) {
                if isCopying {
                    ProgressView()
                        .tint(Theme.onAccent)
                } else {
                    Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                        .contentTransition(.symbolEffect(.replace))
                }
                if !isRound { Text(didCopy ? "Copied" : "Copy") }
            }
        }
        .buttonStyle(CapsuleButtonStyle(kind: .accent, width: isRound ? .round : .hug))
        .disabled(isCopying)
        .accessibilityLabel(didCopy ? "Copied" : "Copy")
        .accessibilityIdentifier("export.copy")
    }

    /// Share settles the edit before it renders, and stays off while the look for private details runs or a box is
    /// being placed, since the edit does not have them hidden yet. Copy and Save wait inside `exportPNG`.
    private var shareLink: some View {
        let shot = ShotPNG(
            settledDocument: { [model] in await model.settledDocument() },
            render: { [model] document in try await model.pngData(of: document) },
            onExport: { [model] in model.trackExport(.share) })
        return ShareLink(item: shot, preview: sharePreview) {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(IconButtonStyle(ground: .clear))
        .disabled(model.isScanning || model.hasPendingScans || model.isPlacing)
        .accessibilityIdentifier("export.share")
    }

    private var sharePreview: SharePreview<Image, Never> {
        if let preview = model.preview {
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

    /// Every way out of the editor ends here, so each edit reports how it ended.
    private func finish() {
        // Copy leaves by itself a second later. A Back tap in that second must not close the editor twice: in the
        // share extension that completes the request twice.
        guard model.trackClosed() else { return }
        onClose()
    }

    /// Keeps this edit in Recent when it has changes, then opens the chosen one in place. Loading runs in the store, off
    /// the main thread, as Home's does. The dock stays as it was asked for.
    private func switchTo(_ edit: RecentEdit) {
        extra = nil
        guard edit.id != model.recentID, !isSwitching else { return }
        isSwitching = true
        Task {
            defer { isSwitching = false }
            if let next = await model.switched(to: edit.id) {
                model.trackClosed()
                Analytics.shared.track(.editorOpened(.recent))
                next.showsDock = dockWasShown
                model = next
            } else {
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

    /// The first time the editor opens, it says what a tap and a drag on the image do.
    private func showDrawHintOnce() {
        // With a tool open a drag does something else, so the hint waits for the next edit.
        guard !didShowDrawHint, model.panel == nil else { return }
        didShowDrawHint = true
        show(Toast(message: EditorModel.gestureHint, symbol: "hand.draw"), for: .seconds(3))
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
            onCopy(png)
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

private struct Toast: Equatable {
    let id = UUID()
    let message: String
    let symbol: String
    var isSuccess = false
}
