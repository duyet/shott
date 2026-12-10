import PhotosUI
import SwiftUI

/// Reads photos picked in the system picker, in the order they were picked. Each is decoded within `pixelBudget`. One
/// that cannot be read is left out.
@MainActor
enum PickedPhotos {
    static func load(_ items: [PhotosPickerItem], pixelBudget: Int) async -> [SourceImage] {
        var images: [SourceImage] = []
        for item in items {
            let data = try? await item.loadTransferable(type: Data.self)
            let image = await Task.detached(priority: .userInitiated) {
                data.flatMap { try? ImageLoader.decode($0, pixelBudget: pixelBudget) }
            }.value
            if let image { images.append(SourceImage(image)) }
        }
        return images
    }
}

/// The screenshots of an edit with two or more, in order, as small rounded squares with the active one ringed. A tap
/// makes one active. A hold offers Replace, Duplicate and Delete, and a drag moves it in the order. "+" adds more
/// from Photos. The layout button at the start opens the arrangement controls.
struct ImageStrip: View {
    let model: EditorModel
    @Binding var showsLayout: Bool
    /// A row in the dock's tray, or a column.
    var axis: Axis = .horizontal
    /// A card of its own, or a plain row inside the dock's tray.
    var isCard = true

    @State private var replacing: UUID?
    @State private var replacement: PhotosPickerItem?

    var body: some View {
        let images = model.document.images
        let stack = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(spacing: 6))
        let strip = ScrollView(axis == .horizontal ? .horizontal : .vertical, showsIndicators: false) {
            stack {
                layoutButton
                ForEach(Array(images.enumerated()), id: \.element.id) { index, image in
                    thumbnail(image, index: index, count: images.count)
                }
                if model.canAddImages {
                    AddImagesButton(model: model, symbol: "plus")
                        .accessibilityIdentifier("strip.add")
                }
            }
            .padding(isCard ? 6 : 0)
        }
        .scrollBounceBehavior(.basedOnSize)
        Group {
            if isCard {
                strip
                    .fixedSize(horizontal: axis == .horizontal, vertical: axis == .vertical)
                    .floatingCard(RoundedRectangle(cornerRadius: 22, style: .continuous))
            } else {
                strip
            }
        }
        .photosPicker(
            isPresented: Binding(get: { replacing != nil }, set: { if !$0 { replacing = nil } }),
            selection: $replacement, matching: .images, preferredItemEncoding: .current
        )
        .onChange(of: replacement) { _, item in
            guard let item, let id = replacing else { return }
            replacement = nil
            replacing = nil
            Task {
                let budget = ImageLoader.pixelBudget(among: model.document.images.count)
                guard let source = await PickedPhotos.load([item], pixelBudget: budget).first else { return }
                await model.replaceImage(id, with: source)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Screenshots")
        .accessibilityIdentifier("editor.strip")
    }

    private var layoutButton: some View {
        Button {
            showsLayout.toggle()
        } label: {
            Image(systemName: model.document.arrangement.style.symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(showsLayout ? Theme.surface : Theme.ink)
                .frame(width: Theme.target, height: Theme.target)
                .background(showsLayout ? Theme.ink : Theme.softFill, in: Circle())
                .contentShape(.circle)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel("Layout")
        .accessibilityValue(model.document.arrangement.style.title)
        .accessibilityIdentifier("strip.layout")
    }

    private func thumbnail(_ image: ShotImage, index: Int, count: Int) -> some View {
        let isActive = image.id == model.document.activeImageID
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return ImageThumbnail(image: image)
            .frame(width: Theme.target, height: Theme.target)
            .clipShape(shape)
            .overlay { shape.strokeBorder(Theme.hairline, lineWidth: 1) }
            .padding(3)
            .overlay {
                if isActive {
                    RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2.5)
                }
            }
            .contentShape(.rect)
            .onTapGesture { model.activateImage(image.id) }
            .draggable(image.id.uuidString)
            .dropDestination(for: String.self) { items, _ in
                guard let id = items.first.flatMap(UUID.init(uuidString:)), id != image.id else { return false }
                model.moveImage(id, to: index)
                return true
            }
            .contextMenu {
                Button("Replace", systemImage: "photo.badge.arrow.down") { replacing = image.id }
                if model.canAddImages {
                    Button("Duplicate", systemImage: "plus.square.on.square") { model.duplicateImage(image.id) }
                }
                Button("Delete", systemImage: "trash", role: .destructive) { model.removeImage(image.id) }
                    .disabled(count < 2)
            }
            .motion(.snappy, value: isActive)
            .accessibilityElement()
            .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
            .accessibilityLabel("Screenshot \(index + 1) of \(count)")
            .accessibilityAction { model.activateImage(image.id) }
            .accessibilityAction(named: "Move earlier") { model.moveImage(image.id, to: index - 1) }
            .accessibilityAction(named: "Move later") { model.moveImage(image.id, to: index + 1) }
            .accessibilityAction(named: "Duplicate") { model.duplicateImage(image.id) }
            .accessibilityAction(named: "Delete") { model.removeImage(image.id) }
            .accessibilityIdentifier("strip.image.\(index)")
    }
}

/// "+" that opens Photos for up to the screenshots that still fit, in the order they are picked.
struct AddImagesButton: View {
    let model: EditorModel
    let symbol: String

    @State private var picked: [PhotosPickerItem] = []

    var body: some View {
        PhotosPicker(
            selection: $picked, maxSelectionCount: max(model.imageRoom, 1), selectionBehavior: .ordered,
            matching: .images, preferredItemEncoding: .current
        ) {
            // A fixed size, so the symbol never outgrows its circle at a large text size.
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: Theme.target, height: Theme.target)
                .background(Theme.softFill, in: Circle())
                .contentShape(.circle)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel("Add screenshots")
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task {
                let total = model.document.images.count + items.count
                let sources = await PickedPhotos.load(items, pixelBudget: ImageLoader.pixelBudget(among: total))
                await model.addImages(sources)
            }
        }
    }
}

/// A screenshot drawn small, from a copy made once off the main thread.
private struct ImageThumbnail: View {
    let image: ShotImage
    @State private var thumbnail: CGImage?

    var body: some View {
        // The top of a tall screenshot, where its title is, reads better than its middle.
        Theme.softFill
            .overlay(alignment: .top) {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .rotationEffect(.degrees(Double(Orientation.normalized(image.quarters)) * 90))
                }
            }
            .task(id: ObjectIdentifier(image.source)) {
                let source = image.source
                thumbnail = await Task.detached(priority: .utility) { Self.small(source.cgImage) }.value
            }
    }

    /// Short side 132 pixels: three times the 44-point square.
    nonisolated private static func small(_ image: CGImage) -> CGImage? {
        let scale = min(132 / Double(max(min(image.width, image.height), 1)), 1)
        let size = PixelSize(
            width: max(Int((Double(image.width) * scale).rounded()), 1),
            height: max(Int((Double(image.height) * scale).rounded()), 1))
        return try? Raster.scaled(image, to: size)
    }
}

extension Arrangement.Style {
    var title: String {
        switch self {
        case .row: "Row"
        case .column: "Column"
        case .grid: "Grid"
        case .cascade: "Cascade"
        }
    }

    var symbol: String {
        switch self {
        case .row: "rectangle.split.3x1"
        case .column: "rectangle.split.1x2"
        case .grid: "square.grid.2x2"
        case .cascade: "square.stack.3d.down.right"
        }
    }
}
