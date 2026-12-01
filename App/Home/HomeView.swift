import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct OpenedShot: Identifiable {
    let id = UUID()
    let source: SourceImage
}

@Observable @MainActor
final class HomeModel {
    var opened: OpenedShot?
    var isLoading = false
    var loadError: String?
    var isFileImporterPresented = false
    var pickerItem: PhotosPickerItem? {
        didSet {
            guard let pickerItem else { return }
            Task { await load(pickerItem) }
        }
    }

    @ObservationIgnored private var didCheckFixture = false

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
        opened = OpenedShot(source: source)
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
    @Environment(\.scenePhase) private var scenePhase
    private let inbox = IncomingImageInbox.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                VStack(alignment: .leading, spacing: 12) {
                    hero
                    if let issue = latest.issue {
                        LatestScreenshotNotice(issue: issue)
                            .padding(.horizontal, 4)
                            .transition(.opacity)
                    }
                }
                secondaryActions
                steps
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(alignment: .top) {
            LinearGradient(colors: [Color.accentColor.opacity(0.16), .clear], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        }
        .fileImporter(
            isPresented: $model.isFileImporterPresented,
            allowedContentTypes: [.image, .png, .jpeg, .heic]
        ) { result in
            model.openFile(result)
        }
        .fullScreenCover(item: $model.opened) { shot in
            EditorView(source: shot.source)
        }
        .sheet(isPresented: $isSettingsPresented) { SettingsView() }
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
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { latest.refresh() }
        }
        .onChange(of: inbox.pending != nil, initial: true) { _, hasPending in
            if hasPending, let source = inbox.take() { model.open(source) }
        }
        .animation(.snappy, value: latest.issue)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Shott")
                    .font(.largeTitle.bold())
                Text("Beautify a screenshot, then copy it anywhere.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button {
                isSettingsPresented = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("home.settings")
        }
        .padding(.top, 8)
    }

    private var hero: some View {
        Button {
            Task {
                if let source = await latest.open() { model.open(source) }
            }
        } label: {
            HeroCard(isLoading: model.isLoading || latest.isLoading, hasNewScreenshot: latest.hasNewScreenshot)
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(model.isLoading || latest.isLoading)
        .sensoryFeedback(.impact(weight: .light), trigger: latest.isLoading)
        .accessibilityIdentifier("home.editLatest")
    }

    private var secondaryActions: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                PhotosPicker(selection: $model.pickerItem, matching: .images, preferredItemEncoding: .current) {
                    ActionTile(title: "Choose from Photos", symbol: "photo.on.rectangle")
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityIdentifier("home.photos")

                Button {
                    model.isFileImporterPresented = true
                } label: {
                    ActionTile(title: "Open File", symbol: "folder")
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityIdentifier("home.openFile")
            }

            PasteButton(supportedContentTypes: [.image]) { providers in
                model.paste(providers)
            }
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(.accentColor)
            .accessibilityIdentifier("home.paste")
        }
        .disabled(model.isLoading)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            StepRow(symbol: "photo", title: "Open a screenshot", detail: "Pick it from Photos or Files, or paste it.")
            StepRow(
                symbol: "rectangle.inset.filled", title: "Add a backdrop",
                detail: "Gradients, colors, shadow and rounded corners.")
            StepRow(symbol: "doc.on.doc", title: "Copy", detail: "A full-resolution PNG, ready to paste.")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 24, style: .continuous))
    }
}

private struct HeroCard: View {
    let isLoading: Bool
    let hasNewScreenshot: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                if isLoading {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 30, weight: .semibold))
                }
            }
            .frame(width: 60, height: 60)
            .background(.white.opacity(0.2), in: .rect(cornerRadius: 18, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if hasNewScreenshot {
                    Text("New")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .foregroundStyle(Color.accentColor)
                        .background(.white, in: .capsule)
                        .offset(x: 14, y: -8)
                        .accessibilityLabel("New screenshot")
                }
            }

            Spacer(minLength: 48)

            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Edit latest screenshot")
                        .font(.title2.bold())
                        .multilineTextAlignment(.leading)
                    Text("Backdrop, crop and copy in a few taps.")
                        .font(.subheadline)
                        .opacity(0.85)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.right")
                    .font(.headline)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.22), in: .circle)
            }
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.accentColor, Color.accentColor.mix(with: .purple, by: 0.35)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .overlay(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(.white.opacity(0.18))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(.white.opacity(0.35), lineWidth: 1)
                        }
                        .frame(width: 86, height: 150)
                        .rotationEffect(.degrees(10))
                        .offset(x: -28, y: 22)
                }
                .clipShape(.rect(cornerRadius: 32, style: .continuous))
        }
        .shadow(color: Color.accentColor.opacity(0.3), radius: 20, y: 10)
        .contentShape(.rect(cornerRadius: 32, style: .continuous))
    }
}

private struct ActionTile: View {
    let title: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24, style: .continuous))
        .contentShape(.rect(cornerRadius: 24, style: .continuous))
    }
}

private struct StepRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}
