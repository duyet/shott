import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// What the editor opens: a new image, or a Recent edit with every setting it was left with.
@MainActor
struct OpenedShot: Identifiable {
    enum Content {
        /// One to `ShotDocument.maxImages` new screenshots, in order.
        case new([SourceImage])
        case recent(ShotDocument, id: UUID)
    }

    let id = UUID()
    let content: Content
    /// Built once when the shot opens. A new screenshot has its private details hidden on open, a Recent does not.
    let model: EditorModel
    let hidesPrivateDetailsOnOpen: Bool

    init(content: Content) {
        self.content = content
        switch content {
        case .new(let sources):
            model = EditorModel(sources: sources)
            hidesPrivateDetailsOnOpen = true
        case .recent(let document, let id):
            model = EditorModel(document: document, recentID: id)
            hidesPrivateDetailsOnOpen = false
        }
    }
}

struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

@Observable @MainActor
final class HomeModel {
    var opened: OpenedShot?
    var isLoading = false
    /// The Recent being read from disk. Taps on any tile are ignored until it is open or has failed.
    private(set) var openingRecentID: UUID?
    var loadError: String?
    var isFileImporterPresented = false
    /// The PNG the share sheet is showing. Its folder is removed when the sheet closes.
    var sharedFile: SharedFile? {
        didSet {
            guard let old = oldValue, old.id != sharedFile?.id else { return }
            try? FileManager.default.removeItem(at: old.url.deletingLastPathComponent())
        }
    }
    private(set) var recents: [RecentEdit] = []
    /// Photos picked in order. Several open as one edit.
    var pickerItems: [PhotosPickerItem] = [] {
        didSet {
            guard !pickerItems.isEmpty else { return }
            let items = pickerItems
            Task { await load(items) }
        }
    }

    @ObservationIgnored private var didCheckFixture = false
    @ObservationIgnored private let store: RecentStore
    @ObservationIgnored private let analytics: Analytics

    init(store: RecentStore = .shared, analytics: Analytics = .shared) {
        self.store = store
        self.analytics = analytics
    }

    func openFixtureIfRequested() {
        guard !didCheckFixture else { return }
        didCheckFixture = true
        if ProcessInfo.processInfo.arguments.contains(SampleScreenshot.photoArgument) {
            do {
                try PhotoBackdropStore.shared.removeAll()
                try PhotoBackdropStore.shared.add(SampleScreenshot.makePhoto())
            } catch {
                preconditionFailure("The fixture photo could not be stored: \(error)")
            }
        }
        if let film = FilmFixture.requested {
            open([SourceImage(film.make())], from: .files)
            return
        }
        if ProcessInfo.processInfo.arguments.contains(SampleScreenshot.severalArgument) {
            open(SampleScreenshot.makeSeveral().map(SourceImage.init), from: .photos)
            return
        }
        guard ProcessInfo.processInfo.arguments.contains(SampleScreenshot.launchArgument) else { return }
        let withPrivateDetail = ProcessInfo.processInfo.arguments.contains(SampleScreenshot.privateDetailArgument)
        open([SourceImage(SampleScreenshot.make(withPrivateDetail: withPrivateDetail))], from: .files)
    }

    func paste(_ providers: [NSItemProvider]) {
        isLoading = true
        Task {
            finishLoading(try? await ImageLoader.load(from: providers), from: .paste)
        }
    }

    func open(_ sources: [SourceImage], from origin: EditorSource) {
        guard !sources.isEmpty else { return }
        opened = OpenedShot(content: .new(Array(sources.prefix(ShotDocument.maxImages))))
        analytics.track(.editorOpened(origin))
    }

    func openFile(_ result: Result<URL, any Error>) {
        guard let url = try? result.get() else {
            analytics.track(.openFailed(.files))
            loadError = "That file couldn't be opened."
            return
        }
        isLoading = true
        Task {
            let image = await Task.detached(priority: .userInitiated) {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                return try? ImageLoader.decode(contentsOf: url)
            }.value
            finishLoading(image, from: .files)
        }
    }

    // MARK: Recent

    /// Opening a Recent can put its backdrop photo back in the photo store. The default backdrop's photo stays.
    private var keptPhotos: Set<String> { EditorModel.defaultPhotoIDs(in: SharedContainer.defaults) }

    func reloadRecents() async {
        recents = await store.list()
    }

    func open(_ recent: RecentEdit) {
        guard openingRecentID == nil, opened == nil else { return }
        openingRecentID = recent.id
        Task {
            defer { openingRecentID = nil }
            guard let document = try? await store.load(recent.id, keeping: keptPhotos) else {
                analytics.track(.openFailed(.recent))
                loadError = "This edit couldn't be opened."
                await reloadRecents()
                return
            }
            opened = OpenedShot(content: .recent(document, id: recent.id))
            analytics.track(.editorOpened(.recent))
        }
    }

    func duplicate(_ recent: RecentEdit) {
        Task {
            if (try? await store.duplicate(recent.id)) != nil {
                await reloadRecents()
            } else {
                loadError = "This edit couldn't be duplicated."
            }
        }
    }

    func delete(_ recent: RecentEdit) {
        Task {
            try? await store.delete(recent.id)
            await reloadRecents()
        }
    }

    /// Renders the edit at full size into a temporary PNG, in a folder of its own, and hands it to the share sheet.
    func share(_ recent: RecentEdit) {
        Task {
            guard let document = try? await store.load(recent.id, keeping: keptPhotos) else {
                loadError = "This edit couldn't be opened."
                return
            }
            let folder = FileManager.default.temporaryDirectory.appending(
                path: "shott-share-\(UUID().uuidString)", directoryHint: .isDirectory)
            let url = folder.appending(path: "Shott.png")
            let written = await Task.detached(priority: .userInitiated) {
                guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil
                else { return false }
                return (try? Exporter.pngData(Renderer.render(document)).write(to: url, options: .atomic)) != nil
            }.value
            if written {
                sharedFile = SharedFile(url: url)
                analytics.track(.exported(.share, document: document, after: nil))
            } else {
                try? FileManager.default.removeItem(at: folder)
                loadError = "This edit couldn't be shared."
            }
        }
    }

    private func load(_ items: [PhotosPickerItem]) async {
        isLoading = true
        let sources = await PickedPhotos.load(
            items, pixelBudget: ImageLoader.pixelBudget(among: items.count))
        pickerItems = []
        isLoading = false
        guard !sources.isEmpty else {
            analytics.track(.openFailed(.photos))
            loadError =
                items.count == 1 ? "This image couldn't be read. Try another one." : "These images couldn't be read."
            return
        }
        open(sources, from: .photos)
    }

    private func finishLoading(_ image: CGImage?, from origin: EditorSource) {
        isLoading = false
        guard let image else {
            analytics.track(.openFailed(origin))
            loadError = "This image couldn't be read. Try another one."
            return
        }
        open([SourceImage(image)], from: origin)
    }
}

struct HomeView: View {
    @State private var model = HomeModel()
    @State private var isSettingsPresented = false
    @State private var hasClipboardImage = HomeView.clipboardHoldsAnotherImage()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutStyle) private var layoutStyle
    private let inbox = IncomingImageInbox.shared

    /// UI tests pass `-appearance dark` or `-appearance light` to capture both appearances on one simulator.
    private static var requestedColorScheme: ColorScheme? {
        switch UserDefaults.standard.string(forKey: "appearance") {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }

    var body: some View {
        screen
            .fileImporter(
                isPresented: $model.isFileImporterPresented,
                allowedContentTypes: [.image, .png, .jpeg, .heic]
            ) { result in
                model.openFile(result)
            }
            .sheet(isPresented: $isSettingsPresented) {
                // Settings can clear Recent.
                Task { await model.reloadRecents() }
            } content: {
                SettingsView()
            }
            .sheet(item: $model.sharedFile) { file in
                ShareSheet(url: file.url)
                    .presentationDetents([.medium, .large])
                    .presentationBackground(Theme.page)
            }
            .alert(
                "Couldn't Open Image",
                isPresented: Binding(
                    get: { model.loadError != nil },
                    set: { if !$0 { model.loadError = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.loadError ?? "")
            }
            .task {
                model.openFixtureIfRequested()
                refreshClipboard()
                await model.reloadRecents()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
                // Posted inside the write, before Copy records its own change count, so look one turn later.
                Task { @MainActor in refreshClipboard() }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                refreshClipboard()
                // The share extension may have kept an edit while the app was in the background.
                Task { await model.reloadRecents() }
            }
            .onChange(of: inbox.pending != nil, initial: true) { _, hasPending in
                if hasPending, let source = inbox.take() { model.open([source], from: .shortcut) }
            }
            // One preference for the whole window. Home and the editor both follow the system.
            .preferredColorScheme(Self.requestedColorScheme)
    }

    /// Home itself, with the editor laid over it while an image is open. Recent scrolls on top, and the ways in sit in
    /// a dock at the bottom edge, where the thumb already is.
    private var screen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                topBar
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow("Home")
                    Theme.headline("Make your screenshot\n", bold: "beautiful")
                        .font(.system(.largeTitle, design: .rounded))
                        .accessibilityAddTraits(.isHeader)
                }
                if Analytics.shared.needsConsent {
                    UsageConsentCard()
                        .transition(.opacity)
                }
                if !model.recents.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Eyebrow("Recent")
                        RecentRow(model: model)
                    }
                }
            }
            // One readable column, centered, so the cards keep their shape on iPad and on a phone on its side.
            .frame(maxWidth: LayoutStyle.readableWidth, alignment: .leading)
            .padding(.horizontal, Theme.Space.page)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        // Not under the open editor: the editor covers it, and Photos and Files must not be found behind it.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.opened == nil { dock }
        }
        .foregroundStyle(Theme.ink)
        .background { Theme.page.ignoresSafeArea() }
        .accessibilityHidden(model.opened != nil)
        .overlay { editor }
        .animation(reduceMotion ? nil : Animation.snappy(duration: 0.28), value: model.opened?.id)
        .motion(.snappy, value: model.recents)
    }

    /// The editor covers Home inside the same window, not as a modal cover. A cover presented while the photo
    /// picker was still closing came up with no safe area, and its bars sat under the status bar.
    @ViewBuilder private var editor: some View {
        if let shot = model.opened {
            EditorView(
                model: shot.model, hidesPrivateDetailsOnOpen: shot.hidesPrivateDetailsOnOpen, onClose: closeEditor,
                onCopy: FilmFixture.keepExport
            )
            .id(shot.id)
            .transition(.opacity)
        }
    }

    /// Recent is read before the editor goes away, so Home is already up to date when it shows.
    private func closeEditor() {
        Task {
            await model.reloadRecents()
            model.opened = nil
        }
    }

    /// An image on the clipboard that Shott did not just copy itself. `hasImages` and `changeCount` do not show the
    /// paste prompt. The pasteboard contents are never read here.
    private static func clipboardHoldsAnotherImage() -> Bool {
        let pasteboard = UIPasteboard.general
        let own = SharedContainer.defaults.object(forKey: SettingKey.ownCopyChangeCount) as? Int
        return pasteboard.hasImages && own != pasteboard.changeCount
    }

    private func refreshClipboard() {
        hasClipboardImage = Self.clipboardHoldsAnotherImage()
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Image("Mark")
                .resizable()
                .scaledToFit()
                .frame(width: 34, height: 34)
                .accessibilityLabel("Shott")
                .accessibilityIdentifier("home.mark")
            Spacer(minLength: 0)
            Button {
                isSettingsPresented = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .floatingCard(Circle())
                    .contentShape(.circle)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("home.settings")
        }
        .padding(.top, 4)
    }

    /// The ways in, pinned to the bottom edge: Photos and Files side by side, and under them a wide Paste card, only
    /// while an image is on the clipboard. Its Paste capsule sits bottom right, where Copy sits in the editor, so
    /// Paste then Copy is two taps on one spot. A phone on its side has little height, so there the three share one
    /// row and Recent keeps room.
    private var dock: some View {
        Group {
            if layoutStyle == .rail {
                HStack(spacing: Theme.Space.gap) {
                    photosEntry
                    filesEntry
                    if hasClipboardImage {
                        railPasteTile
                            .transition(.opacity)
                    }
                }
            } else {
                VStack(spacing: Theme.Space.gap) {
                    HStack(spacing: Theme.Space.gap) {
                        photosEntry
                        filesEntry
                    }
                    if hasClipboardImage {
                        pasteTile
                            .transition(.opacity)
                    }
                }
            }
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(model.isLoading)
        // The same centered column as the content above.
        .frame(maxWidth: LayoutStyle.readableWidth)
        .padding(.horizontal, Theme.Space.page)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        // Solid page, so the Recent tiles do not show through, with a short fade where they slide under.
        .background { Theme.page.ignoresSafeArea(edges: .bottom) }
        .overlay(alignment: .top) {
            LinearGradient(colors: [Theme.page.opacity(0), Theme.page], startPoint: .top, endPoint: .bottom)
                .frame(height: 16)
                .offset(y: -16)
                .allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : .snappy, value: hasClipboardImage)
    }

    /// Shorter on a phone on its side, with smaller art.
    private var entryHeight: CGFloat { layoutStyle == .rail ? 84 : 100 }
    private var entryDoodleSize: CGFloat { layoutStyle == .rail ? 52 : 64 }

    private var photosEntry: some View {
        PhotosPicker(
            selection: $model.pickerItems, maxSelectionCount: 1,
            matching: .images, preferredItemEncoding: .current
        ) {
            EntryTile(
                title: "Photos", doodle: .plantFrame, pastel: .mustard,
                minHeight: entryHeight, doodleSize: entryDoodleSize
            ) { ArrowChip() }
        }
        .accessibilityLabel("Choose from Photos")
        .accessibilityIdentifier("home.photos")
    }

    private var filesEntry: some View {
        Button {
            model.isFileImporterPresented = true
        } label: {
            EntryTile(
                title: "Files", doodle: .folderLeaves, pastel: .mint,
                minHeight: entryHeight, doodleSize: entryDoodleSize
            ) { ArrowChip() }
        }
        .accessibilityLabel("Open File")
        .accessibilityIdentifier("home.openFile")
    }

    /// iOS asks before an app reads the clipboard's pixels, so the card shows line art, not the copied image, until
    /// the user taps Paste.
    private var pasteTile: some View {
        EntryTile(
            title: "Paste", detail: "Your copied image", titleStyle: .title3,
            doodle: .clipboard, pastel: .blush, minHeight: 152, doodleSize: 76, chipInset: 10
        ) {
            pasteButton
        }
    }

    /// On its side the card is a third of the row: too narrow for a title beside the capsule, which says Paste itself.
    private var railPasteTile: some View {
        pasteButton
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: entryHeight)
            .background(Theme.Pastel.blush.color, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    /// The system paste button, which needs no permission prompt. Only it can read the clipboard without asking, so
    /// it is the tap target and carries the identifier.
    private var pasteButton: some View {
        PasteButton(supportedContentTypes: [.image]) { providers in
            model.paste(providers)
        }
        .labelStyle(.titleAndIcon)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        // Coral like Copy in the editor. The system draws the label and may keep it white.
        .tint(Theme.accent)
        .foregroundStyle(Theme.onAccent)
        .accessibilityIdentifier("home.paste")
    }
}

/// Asked once, on the first launch: nothing is collected until the user says yes (Guideline 5.1.1(ii)).
private struct UsageConsentCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Theme.headline("Help make Shott ", bold: "better")
                .font(.system(.title3, design: .rounded))
            Text(
                "Share anonymous counts of the tools you use, how you hide (the style) and the backdrop kind, with "
                    + "rough time bands, and crash reports. Never your screenshots, text or files. You can change "
                    + "this in Settings. The counts and reports go to Google Analytics and PostHog."
            )
            .font(.subheadline)
            .opacity(Theme.mutedOpacity + 0.1)
            .fixedSize(horizontal: false, vertical: true)
            Link(destination: AppLinks.privacy) {
                Label("Read the privacy policy", systemImage: "arrow.up.right")
                    .font(.subheadline.weight(.semibold))
                    .underline()
                    .frame(minHeight: Theme.target, alignment: .leading)
            }
            .accessibilityIdentifier("consent.privacy")
            HStack(spacing: 8) {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { Analytics.shared.setEnabled(true) }
                } label: {
                    Text("Share")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.page)
                        .padding(.horizontal, 20)
                        .frame(height: Theme.target)
                        .background(Theme.ink, in: .capsule)
                }
                .accessibilityIdentifier("consent.allow")
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { Analytics.shared.setEnabled(false) }
                } label: {
                    Text("No thanks")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .frame(height: Theme.target)
                        .background(Theme.ink.opacity(0.08), in: .capsule)
                }
                .accessibilityIdentifier("consent.decline")
            }
            .buttonStyle(PressScaleButtonStyle())
        }
        .foregroundStyle(Theme.ink)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Pastel.sky.color, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}

private struct Eyebrow: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.footnote.weight(.medium))
            .opacity(Theme.mutedOpacity)
    }
}

/// An entry point: the label top-left, line art peeking from the bottom left, and a chip bottom-right.
private struct EntryTile<Chip: View>: View {
    let title: String
    var detail: String?
    var titleStyle: Font.TextStyle = .headline
    let doodle: Doodle.Name
    let pastel: Theme.Pastel
    var minHeight: CGFloat = 100
    var doodleSize: CGFloat = 64
    var chipInset: CGFloat = 14
    @ViewBuilder let chip: Chip
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // Large text: no art, and the chip under the words, so nothing overlaps and the dock stays short.
                VStack(alignment: .leading, spacing: 10) {
                    label
                    chip
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            } else {
                label
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
                    .overlay(alignment: .bottomLeading) {
                        Doodle(doodle, size: doodleSize)
                            .offset(x: 10, y: doodleSize * 0.22)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        chip
                            .padding(chipInset)
                    }
            }
        }
        .foregroundStyle(Theme.ink)
        .background(pastel.color)
        .clipShape(.rect(cornerRadius: Theme.Radius.card, style: .continuous))
        .contentShape(.rect(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(Theme.title(titleStyle, weight: .bold))
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .opacity(Theme.mutedOpacity)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

struct ArrowChip: View {
    var body: some View {
        Image(systemName: "arrow.up.right")
            .font(.footnote.weight(.bold))
            .frame(width: 34, height: 34)
            .background(Theme.ink.opacity(0.1), in: .circle)
            .accessibilityHidden(true)
    }
}
