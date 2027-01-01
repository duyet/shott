import PhotosUI
import SwiftUI
import UIKit

struct BackdropPanel: View {
    let model: EditorModel
    let onToast: (String, String) -> Void

    @State private var showsMore = false
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var photoIDs: [String]
    @State private var isSavingPhotos = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    enum FillKind {
        case solid, colormix, image

        var analyticsLabel: String {
            switch self {
            case .solid: "solid"
            case .colormix: "gradient"
            case .image: "wallpaper"
            }
        }

        init(_ fill: Fill) {
            switch fill {
            case .solid: self = .solid
            case .gradient: self = .colormix
            case .wallpaper, .photo: self = .image
            }
        }
    }

    /// Opens with its photos already listed, so the picked backdrop is in view at once.
    init(model: EditorModel, onToast: @escaping (String, String) -> Void) {
        self.model = model
        self.onToast = onToast
        _photoIDs = State(initialValue: PhotoBackdropStore.shared.list())
    }

    private var backdrop: Backdrop { model.document.backdrop ?? Backdrop() }

    var body: some View {
        ToolTray {
            if showsMore {
                switch FillKind(backdrop.fill) {
                case .solid: EmptyView()
                case .colormix: gradientOptions
                case .image: imageBlur
                }
                SliderCell(title: "Shadow", identifier: "backdrop.slider.shadow", value: value(\.shadow), model: model)
                SliderCell(
                    title: "Corners", identifier: "backdrop.slider.innerRadius", value: value(\.innerRadius),
                    model: model)
                SliderCell(
                    title: "Outer corners", identifier: "backdrop.slider.outerRadius", value: value(\.outerRadius),
                    model: model)
                if model.document.images.count > 1 { LayoutControls(model: model, isCard: false) }
                recenter
                aspect
            } else {
                choices
                keySliders
            }
        } actions: {
            TrayMoreButton(isOn: $showsMore, identifier: "backdrop.advanced")
            BarDeleteButton(identifier: "backdrop.remove", label: "Remove") { model.removeBackdrop() }
        }
        .motion(.snappy(duration: 0.2), value: showsMore)
        .onAppear { photoIDs = PhotoBackdropStore.shared.list() }
        .onChange(of: pickedItems) { _, items in
            guard !items.isEmpty else { return }
            pickedItems = []
            Task { await usePhotos(items) }
        }
    }

    /// One 8 point rhythm between the rows, so the three main sliders fit above the fold.
    private static let gap: CGFloat = 8
    /// The swatch rows have the tray's own edge, so they bleed through no padding.
    private static let inset: CGFloat = 0
    private static let pickLimit = 6

    private func choose(_ fill: Fill) {
        let kind = FillKind(fill)
        if FillKind(backdrop.fill) != kind { Analytics.shared.track(.backdropChosen(kind: kind.analyticsLabel)) }
        model.apply { $0.backdrop?.fill = fill }
    }

    // MARK: Every backdrop, in one row

    /// One tile of the row, identified by the name the row scrolls to. That name has to be the `ForEach` id: on iOS 27
    /// `scrollTo` does nothing with an `.id()` that differs from it.
    private struct Tile<Value>: Identifiable {
        let id: String
        let index: Int
        let value: Value
    }

    private func tiles<Value>(_ values: [Value], id: (Int, Value) -> String) -> [Tile<Value>] {
        values.enumerated().map { Tile(id: id($0.offset, $0.element), index: $0.offset, value: $0.element) }
    }

    private var selectedID: String? {
        // Prefixed: a gradient and a wallpaper can share a name ("sorbet"), and a scroll target must be unique.
        if let id = currentPhotoID { return "photo.\(id)" }
        if let id = currentWallpaperID { return "wallpaper.\(id)" }
        if let id = currentGradient?.presetID { return "gradient.\(id)" }
        guard let solid = currentSolid, let index = BackdropPresets.solids.firstIndex(of: solid) else { return nil }
        return "solid.\(index)"
    }

    private var choices: some View {
        swatchRow(selected: selectedID) {
            Button {
                model.removeBackdrop()
            } label: {
                imageTile(isSelected: false) {
                    Theme.softFill.overlay { Image(systemName: "circle.slash").foregroundStyle(Theme.ink) }
                }
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel("No backdrop")
            .accessibilityIdentifier("backdrop.none")
            PhotosPicker(
                selection: $pickedItems, maxSelectionCount: Self.pickLimit, selectionBehavior: .ordered,
                matching: .images
            ) { yourPhotoTile }
            .buttonStyle(PressScaleButtonStyle())
            .disabled(isSavingPhotos)
            .accessibilityLabel("Your photo")
            .accessibilityIdentifier("backdrop.photo.pick")
            ForEach(tiles(photoIDs) { "photo.\($1)" }) { photoTile($0.value, index: $0.index) }
            ForEach(tiles(BackdropPresets.wallpaperIDs) { "wallpaper.\($1)" }) { wallpaperTile($0.value) }
            ForEach(tiles(BackdropPresets.gradients) { "gradient.\($1.id)" }) { tile in
                gradientSwatch(tile.value, index: tile.index)
            }
            solids
            ColorPicker("Custom Color", selection: customColor, supportsOpacity: false)
                .labelsHidden()
                .frame(width: Theme.target, height: Theme.target)
        }
        .sensoryFeedback(.selection, trigger: selectedID)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("backdrop.choices")
    }

    // MARK: Solid

    private var currentSolid: RGBA? {
        if case .solid(let color) = backdrop.fill { color } else { nil }
    }

    /// What each of `BackdropPresets.solids` is called, in order, so VoiceOver reads a color and not a number.
    private static let solidNames = [
        "White", "Light gray", "Charcoal", "Black", "Coral", "Blue", "Green", "Yellow",
    ]

    private var solids: some View {
        ForEach(tiles(BackdropPresets.solids) { index, _ in "solid.\(index)" }) { tile in
            let (index, color) = (tile.index, tile.value)
            Button {
                choose(.solid(color))
            } label: {
                Circle()
                    .fill(Color(rgba: color))
                    .overlay { Circle().strokeBorder(.primary.opacity(0.15), lineWidth: 0.5) }
                    .frame(width: 30, height: 30)
                    .padding(4)
                    .overlay {
                        if currentSolid == color {
                            Circle().strokeBorder(Theme.accent, lineWidth: 2.5)
                        }
                    }
                    .frame(width: Theme.target, height: Theme.target)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel(
                Self.solidNames.indices.contains(index) ? Self.solidNames[index] : "Color \(index + 1)"
            )
            .accessibilityAddTraits(currentSolid == color ? .isSelected : [])
            .accessibilityIdentifier("solid.\(index)")
        }
    }

    private var customColor: Binding<Color> {
        Binding(
            get: { currentSolid.map { Color(rgba: $0) } ?? .white },
            set: { color in model.applyCoalesced { $0.backdrop?.fill = .solid(RGBA(color: color)) } })
    }

    // MARK: Colormix

    private struct GradientFill: Equatable {
        var presetID: String
        var style: GradientStyle
        var swapped: Bool
        var angle: Double

        var fill: Fill { .gradient(presetID: presetID, style: style, swapped: swapped, angle: angle) }
    }

    private var currentGradient: GradientFill? {
        if case .gradient(let presetID, let style, let swapped, let angle) = backdrop.fill {
            GradientFill(presetID: presetID, style: style, swapped: swapped, angle: angle)
        } else {
            nil
        }
    }

    private func updateGradient(_ change: (inout GradientFill) -> Void) {
        guard var gradient = currentGradient else { return }
        change(&gradient)
        let fill = gradient.fill
        model.apply { $0.backdrop?.fill = fill }
    }

    private static let swatchSide: CGFloat = 38
    private static let swatchRing: CGFloat = 3

    /// One row of swatches that scrolls sideways and bleeds to the panel's edges. It opens with the `selected` swatch
    /// (a tile's `ForEach` id) in view. Every swatch is built at once, so each is there for VoiceOver and the UI tests.
    private func swatchRow(selected: String?, @ViewBuilder _ swatches: () -> some View) -> some View {
        let content = swatches()
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    content
                }
                .padding(.horizontal, max(Self.inset - Self.swatchRing, 0))
            }
            .scrollIndicators(.hidden)
            .task {
                // After the first layout, so the row has its size and every swatch its place.
                guard let selected else { return }
                try? await Task.sleep(for: .milliseconds(50))
                proxy.scrollTo(selected, anchor: .center)
            }
        }
        .frame(height: Self.swatchSide + 2 * Self.swatchRing)
        .padding(.horizontal, -Self.inset)
    }

    private var gradientOptions: some View {
        HStack(spacing: Self.gap) {
            PastelSegmented(
                options: [
                    (value: GradientStyle.linear, title: "Linear"), (value: GradientStyle.mesh, title: "Mesh"),
                ],
                selection: Binding(
                    get: { currentGradient?.style ?? .linear },
                    set: { style in updateGradient { $0.style = style } }),
                isCompact: true
            )
            .frame(maxWidth: 180)

            Spacer(minLength: 0)

            Button {
                updateGradient { $0.swapped.toggle() }
            } label: {
                Image(systemName: "arrow.left.arrow.right")
            }
            .buttonStyle(IconButtonStyle())
            .accessibilityLabel("Swap colors")
            .accessibilityIdentifier("gradient.swap")

            Button {
                updateGradient { $0.angle = ($0.angle + 45).truncatingRemainder(dividingBy: 360) }
            } label: {
                Image(systemName: "rotate.right")
            }
            .buttonStyle(IconButtonStyle())
            .accessibilityLabel("Rotate 45 degrees")
            .accessibilityIdentifier("gradient.rotate")
        }
        .disabled(currentGradient == nil)
    }

    private func gradientSwatch(_ preset: GradientPreset, index: Int) -> some View {
        let current = currentGradient
        let isSelected = current?.presetID == preset.id
        let angle = isSelected ? current?.angle ?? 0 : 0
        let colors = (isSelected && current?.swapped == true ? preset.colors.reversed() : preset.colors).map {
            Color(rgba: $0)
        }
        let radians = angle * .pi / 180
        let start = UnitPoint(x: 0.5 - 0.5 * sin(radians), y: 0.5 - 0.5 * cos(radians))
        let end = UnitPoint(x: 0.5 + 0.5 * sin(radians), y: 0.5 + 0.5 * cos(radians))
        return Button {
            let base = current ?? GradientFill(presetID: preset.id, style: .linear, swapped: false, angle: 0)
            let fill = GradientFill(presetID: preset.id, style: base.style, swapped: base.swapped, angle: base.angle)
                .fill
            choose(fill)
        } label: {
            RoundedRectangle(cornerRadius: Theme.Radius.swatch, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: start, endPoint: end))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.Radius.swatch, style: .continuous)
                        .strokeBorder(.primary.opacity(0.12), lineWidth: 0.5)
                }
                .overlay {
                    if isSelected { SelectionMark() }
                }
                .frame(width: Self.swatchSide, height: Self.swatchSide)
                .padding(Self.swatchRing)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: Theme.Radius.swatch + Self.swatchRing, style: .continuous)
                            .strokeBorder(Theme.accent, lineWidth: 2.5)
                    }
                }
                .motion(.snappy, value: angle)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(preset.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("gradient.\(index)")
    }

    // MARK: Image

    private var currentWallpaperID: String? {
        if case .wallpaper(let id, _) = backdrop.fill { id } else { nil }
    }

    private var currentPhotoID: String? {
        if case .photo(let id, _) = backdrop.fill { id } else { nil }
    }

    private var imageBlur: some View {
        SliderCell(
            title: "Image Blur", identifier: "backdrop.slider.blur",
            value: Binding(
                get: { backdrop.fill.imageBlur ?? 0 },
                set: { blur in
                    model.apply { document in
                        guard let fill = document.backdrop?.fill else { return }
                        document.backdrop?.fill = fill.settingImageBlur(blur)
                    }
                }), model: model
        )
        .disabled(backdrop.fill.imageBlur == nil)
    }

    /// Saves every picked photo, one at a time to keep one decoded photo in memory, and makes the first one picked the
    /// backdrop. The last one is saved first, so the first is the newest and leads the row.
    private func usePhotos(_ items: [PhotosPickerItem]) async {
        isSavingPhotos = true
        defer { isSavingPhotos = false }
        var failed = false
        for (index, item) in items.enumerated().reversed() {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw ImageLoadError.noImage }
                if index == 0 {
                    try await model.setBackdropPhoto(data)
                } else {
                    try await model.addBackdropPhoto(data)
                }
            } catch {
                failed = true
            }
        }
        photoIDs = PhotoBackdropStore.shared.list()
        if failed { onToast("Couldn't use that photo", "exclamationmark.triangle") }
    }

    private func deletePhoto(_ id: String) {
        do {
            try model.deleteBackdropPhoto(id)
            photoIDs = PhotoBackdropStore.shared.list()
        } catch {
            onToast("Couldn't delete that photo", "exclamationmark.triangle")
        }
    }

    private func imageTile<Content: View>(isSelected: Bool, @ViewBuilder content: () -> Content) -> some View {
        Color.clear
            .frame(width: Self.swatchSide, height: Self.swatchSide)
            .overlay { content() }
            .clipShape(.rect(cornerRadius: Theme.Radius.swatch, style: .continuous))
            .overlay {
                if isSelected { SelectionMark() }
            }
            .padding(Self.swatchRing)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: Theme.Radius.swatch + Self.swatchRing, style: .continuous)
                        .strokeBorder(Theme.accent, lineWidth: 2.5)
                }
            }
    }

    private var yourPhotoTile: some View {
        imageTile(isSelected: false) {
            Theme.softFill
                .overlay {
                    if isSavingPhotos {
                        ProgressView()
                    } else {
                        Image(systemName: "photo.badge.plus").foregroundStyle(Theme.ink)
                    }
                }
        }
    }

    private func photoTile(_ id: String, index: Int) -> some View {
        let isSelected = currentPhotoID == id
        return Button {
            choose(.photo(photoID: id, blur: backdrop.fill.imageBlur ?? 0))
        } label: {
            imageTile(isSelected: isSelected) { PhotoThumbnail(id: id) }
        }
        .buttonStyle(PressScaleButtonStyle())
        .contextMenu {
            Button("Delete Photo", systemImage: "trash", role: .destructive) { deletePhoto(id) }
        }
        .accessibilityLabel("Your photo \(index + 1)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "Delete Photo") { deletePhoto(id) }
        .accessibilityIdentifier("backdrop.photo.\(index)")
    }

    private func wallpaperTile(_ id: String) -> some View {
        let isSelected = currentWallpaperID == id
        return Button {
            choose(.wallpaper(wallpaperID: id, blur: backdrop.fill.imageBlur ?? 0))
        } label: {
            imageTile(isSelected: isSelected) { WallpaperThumbnail(id: id) }
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(id.replacingOccurrences(of: "-", with: " ").capitalized)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("wallpaper.\(id)")
    }

    // MARK: Sliders

    private func value(_ keyPath: WritableKeyPath<Backdrop, Double>) -> Binding<Double> {
        Binding(
            get: { model.document.backdrop?[keyPath: keyPath] ?? 0 },
            set: { value in model.apply { $0.backdrop?[keyPath: keyPath] = value } })
    }

    private var keySliders: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Self.gap))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            SliderCell(
                title: "Size", identifier: "backdrop.slider.padding", value: value(\.padding), model: model,
                showsValue: false)
            SliderCell(
                title: "Inset", identifier: "backdrop.slider.inset", value: value(\.inset), model: model,
                showsValue: false)
        }
    }

    private var recenter: some View {
        let isSeveral = model.document.images.count > 1
        return HStack(spacing: 8) {
            Label(
                isSeveral ? "Drag a screenshot to move it. The padding stays equal" : "The picture stays centered",
                systemImage: "hand.draw"
            )
            .font(.footnote)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .opacity(Theme.mutedOpacity)
            Spacer(minLength: 0)
            PanelPillButton(title: "Recenter") {
                model.apply {
                    $0.backdrop?.offsetX = 0
                    $0.backdrop?.offsetY = 0
                }
            }
            .disabled(backdrop.offsetX == 0 && backdrop.offsetY == 0)
            .accessibilityIdentifier("backdrop.recenter")
        }
        .frame(minHeight: Theme.target)
    }

    private var aspect: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Self.gap))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Text("Aspect")
                .font(.subheadline)
                .opacity(Theme.mutedOpacity)
            PastelSegmented(
                options: Aspect.allCases.map { (value: $0, title: $0.displayName) },
                selection: Binding(
                    get: { backdrop.aspect },
                    set: { aspect in model.apply { $0.backdrop?.aspect = aspect } }),
                isCompact: true
            )
        }
    }
}

private struct TilePlaceholder: View {
    var body: some View {
        LinearGradient(colors: [Theme.hairline, Theme.surface], startPoint: .top, endPoint: .bottom)
            .overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
    }
}

/// The small copy of a bundled wallpaper: a full wallpaper per tile would not fit the share extension's memory.
struct WallpaperThumbnail: View {
    let id: String

    var body: some View {
        if let image = Wallpaper.image(named: "\(id)-thumb") {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            TilePlaceholder()
        }
    }
}

/// The small saved copy of a remembered photo. A full photo per tile would not fit the share extension's memory.
private struct PhotoThumbnail: View {
    let id: String
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                TilePlaceholder()
            }
        }
        .task(id: id) { image = UIImage(contentsOfFile: PhotoBackdropStore.shared.thumbnailURL(id).path) }
    }
}

private struct SelectionMark: View {
    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(.black.opacity(0.35), in: .circle)
            .accessibilityHidden(true)
    }
}

private struct SliderCell: View {
    let title: String
    let identifier: String
    @Binding var value: Double
    let model: EditorModel
    var showsValue = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: showsValue && !dynamicTypeSize.isAccessibilitySize ? 104 : nil, alignment: .leading)
            Slider(
                value: $value, in: 0...1,
                onEditingChanged: { editing in
                    if editing { model.beginGesture() } else { model.endGesture() }
                }
            )
            .accessibilityLabel(title)
            .accessibilityIdentifier(identifier)
            if showsValue, !dynamicTypeSize.isAccessibilitySize {
                Text(value, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 40, alignment: .trailing)
            }
        }
        .font(.subheadline)
        .frame(minHeight: Theme.target)
        .sensoryFeedback(.selection, trigger: Int((value * 4).rounded()))
    }
}

extension Aspect {
    var displayName: String {
        switch self {
        case .auto: "Auto"
        case .square: "1:1"
        case .portrait4x5: "4:5"
        case .story9x16: "9:16"
        case .wide16x9: "16:9"
        }
    }
}
