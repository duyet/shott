import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// What the editor opens: a new image, or a Recent edit with every setting it was left with.
struct OpenedShot: Identifiable {
    enum Content {
        case new(SourceImage)
        case recent(ShotDocument, id: UUID)
    }

    let id = UUID()
    let content: Content
}

struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

@Observable @MainActor
final class HomeModel {
    var opened: OpenedShot?
    var isLoading = false
    var loadError: String?
    var isFileImporterPresented = false
    var sharedFile: SharedFile?
    private(set) var recents: [RecentEdit] = []
    var pickerItem: PhotosPickerItem? {
        didSet {
            guard let pickerItem else { return }
            Task { await load(pickerItem) }
        }
    }

    @ObservationIgnored private var didCheckFixture = false
    @ObservationIgnored private let store: RecentStore

    init(store: RecentStore = .shared) {
        self.store = store
    }

    func openFixtureIfRequested() {
        guard !didCheckFixture else { return }
        didCheckFixture = true
        guard ProcessInfo.processInfo.arguments.contains(SampleScreenshot.launchArgument) else { return }
        open(SourceImage(SampleScreenshot.make()), from: .files)
    }

    func paste(_ providers: [NSItemProvider]) {
        isLoading = true
        Task {
            finishLoading(try? await ImageLoader.load(from: providers), from: .paste)
        }
    }

    func open(_ source: SourceImage, from origin: EditorSource) {
        opened = OpenedShot(content: .new(source))
        Analytics.shared.track(.editorOpened(origin))
    }

    func openFile(_ result: Result<URL, any Error>) {
        guard let url = try? result.get() else {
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

    func reloadRecents() async {
        recents = await store.list()
    }

    func open(_ recent: RecentEdit) {
        Task {
            guard let document = try? await store.load(recent.id) else {
                loadError = "This edit couldn't be opened."
                await reloadRecents()
                return
            }
            opened = OpenedShot(content: .recent(document, id: recent.id))
            Analytics.shared.track(.editorOpened(.recent))
        }
    }

    func duplicate(_ recent: RecentEdit) {
        Task {
            if let document = try? await store.load(recent.id), (try? await store.save(document, id: nil)) != nil {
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

    /// Renders the edit at full size into a temporary PNG and hands it to the share sheet.
    func share(_ recent: RecentEdit) {
        Task {
            guard let document = try? await store.load(recent.id) else {
                loadError = "This edit couldn't be opened."
                return
            }
            let url = FileManager.default.temporaryDirectory.appending(path: "Shott.png")
            let written = await Task.detached(priority: .userInitiated) {
                (try? Exporter.pngData(Renderer.render(document)).write(to: url, options: .atomic)) != nil
            }.value
            if written {
                sharedFile = SharedFile(url: url)
                Analytics.shared.track(.exported(.share))
            } else {
                loadError = "This edit couldn't be shared."
            }
        }
    }

    private func load(_ item: PhotosPickerItem) async {
        isLoading = true
        let data = try? await item.loadTransferable(type: Data.self)
        let image = await Task.detached(priority: .userInitiated) {
            data.flatMap { try? ImageLoader.decode($0) }
        }.value
        pickerItem = nil
        finishLoading(image, from: .photos)
    }

    private func finishLoading(_ image: CGImage?, from origin: EditorSource) {
        isLoading = false
        guard let image else {
            loadError = "This image couldn't be read. Try another one."
            return
        }
        open(SourceImage(image), from: origin)
    }
}

struct HomeView: View {
    @State private var model = HomeModel()
    @State private var latest = LatestScreenshot()
    @State private var isSettingsPresented = false
    @State private var hasClipboardImage = UIPasteboard.general.hasImages
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let inbox = IncomingImageInbox.shared

    private var isBusy: Bool { model.isLoading || latest.isLoading }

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
            .sheet(isPresented: $isSettingsPresented) { SettingsView() }
            .sheet(item: $model.sharedFile) { file in
                ShareSheet(url: file.url)
                    .presentationDetents([.medium, .large])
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
                latest.refresh()
                refreshClipboard()
                await model.reloadRecents()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
                refreshClipboard()
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                latest.refresh()
                refreshClipboard()
                // The share extension may have kept an edit while the app was in the background.
                Task { await model.reloadRecents() }
            }
            .onChange(of: inbox.pending != nil, initial: true) { _, hasPending in
                if hasPending, let source = inbox.take() { model.open(source, from: .shortcut) }
            }
            // One preference for the whole window. Home and the editor both follow the system.
            .preferredColorScheme(Self.requestedColorScheme)
    }

    /// Home itself, with the editor laid over it while an image is open.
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
                if let issue = latest.issue {
                    LatestScreenshotNotice(issue: issue)
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                        .transition(.opacity)
                }
                if Analytics.shared.needsConsent {
                    UsageConsentCard()
                        .transition(.opacity)
                }
                entryTiles
                if !model.recents.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Eyebrow("Recent")
                        RecentRow(model: model)
                    }
                }
            }
            .padding(.horizontal, Theme.Space.page)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .foregroundStyle(Theme.ink)
        .background { Theme.page.ignoresSafeArea() }
        .accessibilityHidden(model.opened != nil)
        .overlay { editor }
        .animation(reduceMotion ? nil : Animation.snappy(duration: 0.28), value: model.opened?.id)
        .animation(.snappy, value: latest.issue)
        .animation(.snappy, value: model.recents)
    }

    /// The editor covers Home inside the same window, not as a modal cover. A cover presented while the photo
    /// picker was still closing came up with no safe area, and its bars sat under the status bar.
    @ViewBuilder private var editor: some View {
        if let shot = model.opened {
            Group {
                switch shot.content {
                case .new(let source):
                    EditorView(source: source, onClose: closeEditor)
                case .recent(let document, let id):
                    EditorView(document: document, recentID: id, onClose: closeEditor)
                }
            }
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

    /// `hasImages` does not show the paste prompt. The pasteboard contents are never read here.
    private func refreshClipboard() {
        hasClipboardImage = UIPasteboard.general.hasImages
    }

    private func openLatest() {
        Task {
            if let source = await latest.open() { model.open(source, from: .latest) }
        }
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

    /// The four ways in, as pastel tiles. Paste carries the system paste button, which needs no permission prompt.
    private var entryTiles: some View {
        Grid(horizontalSpacing: Theme.Space.gap, verticalSpacing: Theme.Space.gap) {
            GridRow {
                Button(action: openLatest) {
                    EntryTile(title: "Latest\nscreenshot", doodle: .shot, pastel: .lavender, preview: latest.thumbnail)
                    {
                        ArrowChip(isBusy: isBusy)
                    }
                    .overlay(alignment: .topTrailing) {
                        if latest.thumbnail == nil {
                            Doodle(.sparkle, size: 22)
                                .padding(.top, 52)
                                .padding(.trailing, 36)
                        }
                    }
                }
                .disabled(isBusy)
                .sensoryFeedback(.impact(weight: .light), trigger: latest.isLoading)
                .accessibilityLabel("Edit latest screenshot")
                .accessibilityValue(
                    EntryTileValue.latest(hasPreview: latest.thumbnail != nil, isNew: latest.hasNewScreenshot)
                )
                .accessibilityIdentifier("home.editLatest")

                PhotosPicker(selection: $model.pickerItem, matching: .images, preferredItemEncoding: .current) {
                    EntryTile(title: "Photos", doodle: .plantFrame, pastel: .mustard) { ArrowChip() }
                }
                .accessibilityLabel("Choose from Photos")
                .accessibilityIdentifier("home.photos")
            }
            GridRow {
                Button {
                    model.isFileImporterPresented = true
                } label: {
                    EntryTile(title: "Files", doodle: .folderLeaves, pastel: .mint) { ArrowChip() }
                }
                .accessibilityLabel("Open File")
                .accessibilityIdentifier("home.openFile")

                EntryTile(title: "Paste", doodle: .clipboard, pastel: .blush, isMuted: !hasClipboardImage) {
                    PasteButton(supportedContentTypes: [.image]) { providers in
                        model.paste(providers)
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .tint(Theme.ink)
                    .accessibilityValue(EntryTileValue.paste(hasImage: hasClipboardImage))
                    .accessibilityIdentifier("home.paste")
                }
            }
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(model.isLoading)
    }

    // MARK: Bottom bar

    /// The floating primary action: one ink capsule with the camera drawn inside it. It opens the latest screenshot
    /// from anywhere on Home, however far the page has scrolled.
    private var bottomBar: some View {
        Button(action: openLatest) {
            HStack(spacing: 10) {
                ZStack {
                    if isBusy {
                        ProgressView()
                            .tint(Theme.page)
                    } else {
                        Doodle(.cameraBold, size: 28)
                    }
                }
                .frame(width: 30, height: 30)
                Text("Edit latest")
                    .font(Theme.title(.headline, weight: .bold))
            }
            .foregroundStyle(Theme.page)
            .padding(.leading, 18)
            .padding(.trailing, 24)
            .frame(height: 56)
            .background(Theme.ink, in: .capsule)
            .overlay(alignment: .topTrailing) {
                if latest.hasNewScreenshot {
                    Circle()
                        .fill(Theme.accent)
                        .overlay { Circle().strokeBorder(Theme.page, lineWidth: 2) }
                        .frame(width: 14, height: 14)
                        .offset(x: -2, y: 2)
                }
            }
            .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
            .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .padding(.top, 12)
        .padding(.bottom, 10)
        .disabled(isBusy)
        .accessibilityLabel("Edit latest screenshot")
        .accessibilityIdentifier("home.latestBar")
    }
}

/// Asked once, on the first launch: nothing is collected until the user says yes (Guideline 5.1.1(ii)).
private struct UsageConsentCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Theme.headline("Help make Shott ", bold: "better")
                .font(.system(.title3, design: .rounded))
            Text(
                "Share anonymous counts of the tools you use and crash reports. Never your screenshots, text or "
                    + "files. You can change this in Settings."
            )
            .font(.subheadline)
            .opacity(0.7)
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button {
                    withAnimation(.snappy) { Analytics.shared.setEnabled(true) }
                } label: {
                    Text("Share")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.page)
                        .padding(.horizontal, 20)
                        .frame(height: 40)
                        .background(Theme.ink, in: .capsule)
                }
                .accessibilityIdentifier("consent.allow")
                Button {
                    withAnimation(.snappy) { Analytics.shared.setEnabled(false) }
                } label: {
                    Text("No thanks")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .frame(height: 40)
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

/// The small gray label above a heading or a section.
private struct Eyebrow: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.footnote.weight(.medium))
            .opacity(0.5)
    }
}

/// An entry point: the label top-left, line art peeking from the bottom, and a round chip bottom-right.
private struct EntryTile<Chip: View>: View {
    let title: String
    let doodle: Doodle.Name
    let pastel: Theme.Pastel
    var preview: UIImage?
    var isMuted = false
    @ViewBuilder let chip: Chip

    var body: some View {
        Text(title)
            .font(Theme.title(.headline, weight: .bold))
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.leading)
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 148, alignment: .topLeading)
            .overlay(alignment: .bottomLeading) {
                if let preview {
                    // The newest screenshot as a small tilted card, top of the screen showing, like a print on the tile.
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 66, height: 112, alignment: .top)
                        .clipShape(.rect(cornerRadius: 12, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white, lineWidth: 3)
                        }
                        .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                        .rotationEffect(.degrees(-7))
                        .offset(x: 22, y: 34)
                        .accessibilityHidden(true)
                } else {
                    Doodle(doodle, size: 104)
                        .saturation(isMuted ? 0 : 1)
                        .opacity(isMuted ? 0.4 : 1)
                        .offset(x: 12, y: 22)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                chip
                    .padding(14)
            }
            .background(pastel.color)
            .opacity(isMuted ? 0.6 : 1)
            .clipShape(.rect(cornerRadius: Theme.Radius.card, style: .continuous))
            .contentShape(.rect(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}

/// The round arrow every tappable card carries.
struct ArrowChip: View {
    var isBusy = false

    var body: some View {
        ZStack {
            if isBusy {
                ProgressView()
            } else {
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.bold))
            }
        }
        .frame(width: 34, height: 34)
        .background(Theme.ink.opacity(0.1), in: .circle)
        .accessibilityHidden(true)
    }
}
