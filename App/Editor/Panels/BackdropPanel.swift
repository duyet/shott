import PhotosUI
import SwiftUI
import UIKit

struct BackdropPanel: View {
    let model: EditorModel
    let onToast: (String, String) -> Void

    @State private var kind: FillKind
    @State private var showsMore = false
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var photoIDs: [String]
    @State private var isSavingPhotos = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum FillKind: String, CaseIterable, Identifiable {
        case solid = "Solid", colormix = "Colormix", image = "Image"

        var id: Self { self }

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

    /// Opens on the tab of the current backdrop, with its photos already listed, so the picked item is in view at once.
    init(model: EditorModel, onToast: @escaping (String, String) -> Void) {
        self.model = model
        self.onToast = onToast
        _kind = State(initialValue: FillKind((model.document.backdrop ?? Backdrop()).fill))
        _photoIDs = State(initialValue: PhotoBackdropStore.shared.list())
    }

    private var backdrop: Backdrop { model.document.backdrop ?? Backdrop() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Self.gap) {
                header
                PastelSegmented(
                    options: FillKind.allCases.map { (value: $0, title: $0.rawValue) }, selection: kindBinding)

                switch kind {
                case .solid: solids
                case .colormix: gradients
                case .image: images
                }

                sliders
                if model.document.images.count > 1 { LayoutControls(model: model, isCard: false) }
                recenter
                if showsMore {
                    aspect
                }
            }
            .padding(.horizontal, Self.inset)
            .padding(.top, 20)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear {
            kind = FillKind(backdrop.fill)
            photoIDs = PhotoBackdropStore.shared.list()
        }
        .onChange(of: pickedItems) { _, items in
            guard !items.isEmpty else { return }
            pickedItems = []
            Task { await usePhotos(items) }
        }
        .onChange(of: model.document.backdrop?.fill) { _, fill in
            if let fill { kind = FillKind(fill) }
        }
    }

    /// One 8 point rhythm between the rows, so the three main sliders fit above the fold.
    private static let gap: CGFloat = 8
    private static let inset: CGFloat = 16
    /// How many photos one pick can add.
    private static let pickLimit = 6

    private var header: some View {
        PanelHeader(title: Theme.headline("Pick a ", bold: "backdrop")) {
            PanelPillButton(title: "Remove", role: .destructive) { model.removeBackdrop() }
                .accessibilityIdentifier("backdrop.remove")
            PanelDoneButton { model.panel = nil }
        }
    }

    private var kindBinding: Binding<FillKind> {
        Binding(
            get: { kind },
            set: { next in
                kind = next
                guard FillKind(backdrop.fill) != next, let fill = defaultFill(for: next) else { return }
                model.apply { $0.backdrop?.fill = fill }
                Analytics.shared.track(.backdropChosen(kind: next.analyticsLabel))
            })
    }

    private func defaultFill(for kind: FillKind) -> Fill? {
        switch kind {
        case .solid:
            BackdropPresets.solids.first.map { .solid($0) }
        case .colormix:
            BackdropPresets.gradients.first.map { .gradient(presetID: $0.id, style: .linear, swapped: false, angle: 0) }
        case .image:
            BackdropPresets.wallpaperIDs.first.map { .wallpaper(wallpaperID: $0, blur: 0) }
        }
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
        HStack(spacing: 0) {
            ForEach(Array(BackdropPresets.solids.enumerated()), id: \.offset) { index, color in
                Button {
                    model.apply { $0.backdrop?.fill = .solid(color) }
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
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, minHeight: Theme.target)
                .accessibilityLabel(
                    Self.solidNames.indices.contains(index) ? Self.solidNames[index] : "Color \(index + 1)"
                )
                .accessibilityAddTraits(currentSolid == color ? .isSelected : [])
                .accessibilityIdentifier("solid.\(index)")
            }
            ColorPicker("Custom Color", selection: customColor, supportsOpacity: false)
                .labelsHidden()
                .frame(maxWidth: .infinity)
        }
        .sensoryFeedback(.selection, trigger: currentSolid)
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

    private static let swatchSide: CGFloat = 40
    private static let swatchRing: CGFloat = 3

    /// One row of swatches that scrolls sideways and bleeds to the panel's edges. It opens with the `selected` swatch
    /// (a `ForEach` id) in view.
    private func swatchRow(selected: String?, @ViewBuilder _ swatches: () -> some View) -> some View {
        let content = swatches()
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 2) {
                    content
                }
                .padding(.horizontal, Self.inset - Self.swatchRing)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                if let selected { proxy.scrollTo(selected, anchor: .center) }
            }
        }
        .frame(height: Self.swatchSide + 2 * Self.swatchRing)
        .padding(.horizontal, -Self.inset)
    }

    private var gradients: some View {
        VStack(spacing: Self.gap) {
            swatchRow(selected: currentGradient?.presetID) {
                ForEach(Array(BackdropPresets.gradients.enumerated()), id: \.element.id) { index, preset in
                    gradientSwatch(preset, index: index)
                }
            }
            .sensoryFeedback(.selection, trigger: currentGradient?.presetID)

            HStack(spacing: Self.gap) {
                PastelSegmented(
                    options: [
                        (value: GradientStyle.linear, title: "Linear"), (value: GradientStyle.mesh, title: "Mesh"),
                    ],
                    selection: Binding(
                        get: { currentGradient?.style ?? .linear },
                        set: { style in updateGradient { $0.style = style } })
                )
                .frame(maxWidth: 180)

                Spacer(minLength: 0)

                Button {
                    updateGradient { $0.swapped.toggle() }
                } label: {
                    RoundIcon(symbol: "arrow.left.arrow.right")
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel("Swap colors")
                .accessibilityIdentifier("gradient.swap")

                Button {
                    updateGradient { $0.angle = ($0.angle + 45).truncatingRemainder(dividingBy: 360) }
                } label: {
                    RoundIcon(symbol: "arrow.clockwise")
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel("Rotate 45 degrees")
                .accessibilityIdentifier("gradient.rotate")
            }
            .disabled(currentGradient == nil)
        }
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
            model.apply { $0.backdrop?.fill = fill }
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
        .buttonStyle(.plain)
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

    /// Your photo first, then the photos Shott remembers, then the bundled wallpapers.
    private var images: some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            swatchRow(selected: currentPhotoID ?? currentWallpaperID) {
                PhotosPicker(
                    selection: $pickedItems, maxSelectionCount: Self.pickLimit, selectionBehavior: .ordered,
                    matching: .images
                ) { yourPhotoTile }
                .buttonStyle(.plain)
                .disabled(isSavingPhotos)
                .accessibilityLabel("Your photo")
                .accessibilityIdentifier("backdrop.photo.pick")
                ForEach(Array(photoIDs.enumerated()), id: \.element) { index, id in photoTile(id, index: index) }
                ForEach(BackdropPresets.wallpaperIDs, id: \.self) { id in wallpaperTile(id) }
            }
            .sensoryFeedback(.selection, trigger: currentWallpaperID ?? currentPhotoID)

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

    /// The square every image choice sits in, with the selection ring and mark.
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
            let blur = backdrop.fill.imageBlur ?? 0
            model.apply { $0.backdrop?.fill = .photo(photoID: id, blur: blur) }
        } label: {
            imageTile(isSelected: isSelected) { PhotoThumbnail(id: id) }
        }
        .buttonStyle(.plain)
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
            let blur = backdrop.fill.imageBlur ?? 0
            model.apply { $0.backdrop?.fill = .wallpaper(wallpaperID: id, blur: blur) }
        } label: {
            imageTile(isSelected: isSelected) {
                // The small copy: a full wallpaper per tile would not fit the share extension's memory.
                if let image = Wallpaper.image(named: "\(id)-thumb") {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    TilePlaceholder()
                }
            }
        }
        .buttonStyle(.plain)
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

    /// Size, Inset, Shadow and Corners cover most backdrops. The rest waits behind More.
    private var sliders: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Self.gap))
            : AnyLayout(GridLayout(horizontalSpacing: 16, verticalSpacing: Self.gap))
        return layout {
            GridRow {
                SliderCell(title: "Size", identifier: "backdrop.slider.padding", value: value(\.padding), model: model)
                SliderCell(title: "Inset", identifier: "backdrop.slider.inset", value: value(\.inset), model: model)
            }
            GridRow {
                SliderCell(title: "Shadow", identifier: "backdrop.slider.shadow", value: value(\.shadow), model: model)
                SliderCell(
                    title: "Corners", identifier: "backdrop.slider.innerRadius", value: value(\.innerRadius),
                    model: model)
            }
            GridRow {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { showsMore.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Text("More")
                        Image(systemName: "chevron.down")
                            .rotationEffect(.degrees(showsMore ? 180 : 0))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: Theme.target)
                    .background(EditorTool.backdrop.pastel.color, in: .capsule)
                    .contentShape(.capsule)
                }
                .buttonStyle(PressScaleButtonStyle())
                .gridCellAnchor(.bottom)
                .accessibilityValue(showsMore ? "Expanded" : "Collapsed")
                .accessibilityIdentifier("backdrop.advanced")
                if showsMore {
                    SliderCell(
                        title: "Outer corners", identifier: "backdrop.slider.outerRadius", value: value(\.outerRadius),
                        model: model)
                }
            }
        }
    }

    /// The screenshot moves by dragging it on the canvas. This row says so and puts it back in the middle.
    private var recenter: some View {
        HStack(spacing: 8) {
            Label("Drag the screenshot to move it", systemImage: "hand.draw")
                .font(.footnote)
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
    }

    private var aspect: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Aspect")
                .font(.subheadline)
                .opacity(Theme.mutedOpacity)
            PastelSegmented(
                options: Aspect.allCases.map { (value: $0, title: $0.displayName) },
                selection: Binding(
                    get: { backdrop.aspect },
                    set: { aspect in model.apply { $0.backdrop?.aspect = aspect } })
            )
        }
    }
}

/// Stands in for an image tile whose picture is missing or still loading.
private struct TilePlaceholder: View {
    var body: some View {
        LinearGradient(colors: [Theme.hairline, Theme.surface], startPoint: .top, endPoint: .bottom)
            .overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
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

/// A small round icon button on the soft panel track.
private struct RoundIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Theme.ink)
            .frame(width: Theme.target, height: Theme.target)
            .background(Theme.softFill, in: .circle)
            .contentShape(.circle)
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

/// A labelled 0–1 slider. A drag is one undo step; ticks at each quarter.
private struct SliderCell: View {
    let title: String
    let identifier: String
    @Binding var value: Double
    let model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer(minLength: 4)
                Text(value, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .lineLimit(1)
            Slider(
                value: $value, in: 0...1,
                onEditingChanged: { editing in
                    if editing { model.beginGesture() } else { model.endGesture() }
                }
            )
            .accessibilityLabel(title)
            .accessibilityIdentifier(identifier)
        }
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
