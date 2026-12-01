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
        open(SampleScreenshot.make())
    }

    func paste(_ providers: [NSItemProvider]) {
        isLoading = true
        Task {
            finishLoading(try? await ImageLoader.load(from: providers))
        }
    }

    func open(_ source: SourceImage) {
        opened = OpenedShot(content: .new(source))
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
            finishLoading(image)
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
    /// `authorize` shows the paywall and returns false when the edit uses a Pro backdrop.
    func share(_ recent: RecentEdit, authorize: @escaping @MainActor (ShotDocument) -> Bool) {
        Task {
            guard let document = try? await store.load(recent.id) else {
                loadError = "This edit couldn't be opened."
                return
            }
            guard authorize(document) else { return }
            let url = FileManager.default.temporaryDirectory.appending(path: "Shott.png")
            let written = await Task.detached(priority: .userInitiated) {
                (try? Exporter.pngData(Renderer.render(document)).write(to: url, options: .atomic)) != nil
            }.value
            if written {
                sharedFile = SharedFile(url: url)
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
        finishLoading(image)
    }

    private func finishLoading(_ image: CGImage?) {
        isLoading = false
        guard let image else {
            loadError = "This image couldn't be read. Try another one."
            return
        }
        open(image)
    }

    private func open(_ image: CGImage) {
        open(SourceImage(image))
    }
}

struct HomeView: View {
    @State private var model = HomeModel()
    @State private var latest = LatestScreenshot()
    @State private var isSettingsPresented = false
    @Environment(PurchaseStore.self) private var store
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
            .paywallSheet()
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
                await model.reloadRecents()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { latest.refresh() }
            }
            .onChange(of: inbox.pending != nil, initial: true) { _, hasPending in
                if hasPending, let source = inbox.take() { model.open(source) }
            }
            // One preference for the whole window: the editor is always dark, and Home follows the system.
            .preferredColorScheme(model.opened == nil ? Self.requestedColorScheme : .dark)
    }

    /// Home itself, with the editor laid over it while an image is open.
    private var screen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                topBar
                headline
                if let issue = latest.issue {
                    LatestScreenshotNotice(issue: issue)
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                        .transition(.opacity)
                }
                if model.recents.isEmpty {
                    EmptyHome()
                } else {
                    RecentGrid(model: model) { document in store.authorize(document) }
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

    private var topBar: some View {
        HStack(spacing: 10) {
            Image("Doodles/wordmark")
                .resizable()
                .scaledToFit()
                .frame(height: 40)
                .accessibilityLabel("Shott")
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home.wordmark")
            Spacer(minLength: 0)
            PasteButton(supportedContentTypes: [.image]) { providers in
                model.paste(providers)
            }
            .labelStyle(.iconOnly)
            .buttonBorderShape(.circle)
            .tint(Theme.ink)
            .disabled(model.isLoading)
            .accessibilityIdentifier("home.paste")
            Button {
                isSettingsPresented = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.body.weight(.semibold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("home.settings")
        }
        .padding(.top, 4)
    }

    private var headline: some View {
        Group {
            if model.recents.isEmpty {
                Theme.headline("Make your\n", bold: "screenshots", " shine")
            } else {
                Theme.headline("Pick up where\nyou ", bold: "left off")
            }
        }
        .font(.system(.largeTitle, design: .rounded))
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Bottom bar

    /// A glass pill with Photos and Files, and the dark square in the middle that opens the latest screenshot.
    private var bottomBar: some View {
        HStack(spacing: 0) {
            PhotosPicker(selection: $model.pickerItem, matching: .images, preferredItemEncoding: .current) {
                BarIcon(symbol: "photo.on.rectangle")
            }
            .accessibilityLabel("Choose from Photos")
            .accessibilityIdentifier("home.photos")

            Color.clear
                .frame(width: 88, height: 1)

            Button {
                model.isFileImporterPresented = true
            } label: {
                BarIcon(symbol: "folder")
            }
            .accessibilityLabel("Open File")
            .accessibilityIdentifier("home.openFile")
        }
        .buttonStyle(PressScaleButtonStyle())
        .padding(.horizontal, 10)
        .glassEffect(.regular, in: .capsule)
        .overlay { latestButton }
        .foregroundStyle(Theme.ink)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .disabled(model.isLoading)
    }

    private var latestButton: some View {
        Button {
            Task {
                if let source = await latest.open() { model.open(source) }
            }
        } label: {
            ZStack {
                if isBusy {
                    ProgressView()
                        .tint(Theme.page)
                } else {
                    Doodle(.cameraBold, size: 44)
                }
            }
            .foregroundStyle(Theme.page)
            .frame(width: 72, height: 72)
            .background(Theme.ink, in: .rect(cornerRadius: 24, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if latest.hasNewScreenshot {
                    Circle()
                        .fill(Theme.accent)
                        .overlay { Circle().strokeBorder(Theme.ink, lineWidth: 2) }
                        .frame(width: 16, height: 16)
                        .offset(x: 4, y: -4)
                }
            }
            .shadow(color: .black.opacity(0.22), radius: 10, y: 6)
            .contentShape(.rect(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(isBusy)
        .sensoryFeedback(.impact(weight: .light), trigger: latest.isLoading)
        .accessibilityLabel("Edit latest screenshot")
        .accessibilityValue(latest.hasNewScreenshot ? "New screenshot" : "")
        .accessibilityIdentifier("home.editLatest")
    }
}

private struct BarIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.title3.weight(.medium))
            .frame(width: 68, height: 62)
            .contentShape(.rect)
    }
}

/// The first-run screen: one illustrated card, and two that say what the editor does.
private struct EmptyHome: View {
    var body: some View {
        VStack(spacing: Theme.Space.gap) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Start with a screenshot")
                    .font(Theme.title(.title3, weight: .bold))
                Text("Tap the camera for your latest one.")
                    .font(.subheadline)
                    .opacity(0.66)
            }
            .padding(22)
            .frame(maxWidth: .infinity, minHeight: 286, alignment: .topLeading)
            .overlay(alignment: .bottomTrailing) {
                Doodle(.shot, size: 212)
                    .rotationEffect(.degrees(7))
                    .offset(x: 18, y: -6)
            }
            .overlay(alignment: .bottomLeading) {
                Doodle(.camera, size: 112)
                    .rotationEffect(.degrees(-8))
                    .offset(x: 24, y: -18)
            }
            .overlay(alignment: .bottomLeading) {
                Doodle(.sparkle, size: 30)
                    .offset(x: 130, y: -158)
            }
            .card(Theme.Pastel.lavender.color)

            HStack(spacing: Theme.Space.gap) {
                InfoCard(
                    symbol: "rectangle.inset.filled", title: "Backdrops",
                    detail: "Gradients, wallpapers, shadow and corners.", pastel: .mustard)
                InfoCard(
                    symbol: "eye.slash", title: "Redact", detail: "Erase, pixelate or hide only the text.",
                    pastel: .mint)
            }
        }
    }
}

private struct InfoCard: View {
    let symbol: String
    let title: String
    let detail: String
    let pastel: Theme.Pastel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol)
                .font(.title3.weight(.medium))
                .padding(.bottom, 14)
                .accessibilityHidden(true)
            Text(title)
                .font(Theme.title(.headline, weight: .bold))
            Text(detail)
                .font(.footnote)
                .opacity(0.66)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 136, alignment: .topLeading)
        .card(pastel.color)
        .accessibilityElement(children: .combine)
    }
}
