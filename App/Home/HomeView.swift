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
    var isPickerPresented = false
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
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }) else {
            loadError = "The clipboard doesn't contain an image."
            return
        }
        isLoading = true
        _ = provider.loadDataRepresentation(for: .image) { data, _ in
            let image = data.flatMap(ImageLoading.cgImage(from:))
            Task { @MainActor in self.finishLoading(image) }
        }
    }

    private func load(_ item: PhotosPickerItem) async {
        isLoading = true
        let data = try? await item.loadTransferable(type: Data.self)
        let image = await Task.detached(priority: .userInitiated) {
            data.flatMap(ImageLoading.cgImage(from:))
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
        opened = OpenedShot(source: SourceImage(image))
    }
}

struct HomeView: View {
    @State private var model = HomeModel()
    @State private var latest = LatestScreenshot()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                hero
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
        .photosPicker(isPresented: $model.isPickerPresented, selection: $model.pickerItem,
                      matching: .images, preferredItemEncoding: .current)
        .fullScreenCover(item: $model.opened) { shot in
            EditorView(source: shot.source)
        }
        .alert("Couldn't Open Image", isPresented: Binding(
            get: { model.loadError != nil },
            set: { if !$0 { model.loadError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.loadError ?? "")
        }
        .task {
            model.openFixtureIfRequested()
            openIncoming()
            latest.refresh()
        }
        .onChange(of: IncomingImageInbox.shared.pending) { openIncoming() }
        .onChange(of: scenePhase) { if scenePhase == .active { latest.refresh() } }
    }

    private func openIncoming() {
        if let source = IncomingImageInbox.shared.take() {
            model.opened = OpenedShot(source: source)
        }
    }

    private func openLatest() {
        Task {
            if let source = await latest.open() {
                model.opened = OpenedShot(source: source)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Shott")
                .font(.largeTitle.bold())
            Text("Beautify a screenshot, then copy it anywhere.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: openLatest) {
                HeroCard(isLoading: model.isLoading || latest.isLoading, hasNewScreenshot: latest.hasNewScreenshot)
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(model.isLoading || latest.isLoading)
            .sensoryFeedback(.impact(weight: .light), trigger: latest.isLoading)
            .accessibilityIdentifier("home.editLatest")

            if let issue = latest.issue {
                LatestScreenshotNotice(issue: issue)
                    .padding(.horizontal, 6)
            }
        }
    }

    private var secondaryActions: some View {
        HStack(spacing: 12) {
            PasteButton(supportedContentTypes: [.image]) { providers in
                model.paste(providers)
            }
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(.accentColor)
            .accessibilityIdentifier("home.paste")

            PhotosPicker(selection: $model.pickerItem, matching: .images, preferredItemEncoding: .current) {
                Label("Photos", systemImage: "photo.on.rectangle")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .accessibilityIdentifier("home.photos")
        }
        .disabled(model.isLoading)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            StepRow(symbol: "photo", title: "Open a screenshot", detail: "Paste it, or pick it from Photos.")
            StepRow(symbol: "rectangle.inset.filled", title: "Add a backdrop", detail: "Gradients, colors, shadow and rounded corners.")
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

            Spacer(minLength: 48)

            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Edit latest screenshot")
                        .font(.title2.bold())
                        .multilineTextAlignment(.leading)
                    Text(hasNewScreenshot ? "You have a new screenshot." : "Backdrop, crop and copy in a few taps.")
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
                .fill(LinearGradient(colors: [Color.accentColor, Color.accentColor.mix(with: .purple, by: 0.35)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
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
