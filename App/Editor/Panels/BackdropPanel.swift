import SwiftUI
import UIKit

struct BackdropPanel: View {
    let model: EditorModel
    let onToast: (String, String) -> Void

    @Environment(PurchaseStore.self) private var store
    @State private var kind: FillKind = .colormix
    @State private var isPaywallPresented = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    enum FillKind: String, CaseIterable, Identifiable {
        case solid = "Solid", colormix = "Colormix", image = "Image"

        var id: Self { self }

        init(_ fill: Fill) {
            switch fill {
            case .solid: self = .solid
            case .gradient: self = .colormix
            case .wallpaper: self = .image
            }
        }
    }

    private var backdrop: Backdrop { model.document.backdrop ?? Backdrop() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                Picker("Fill", selection: kindBinding) {
                    ForEach(FillKind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("backdrop.fillKind")

                switch kind {
                case .solid: solids
                case .colormix: gradients
                case .image: wallpapers
                }

                sliders
                aspect
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 32)
        }
        .scrollBounceBehavior(.basedOnSize)
        .sheet(isPresented: $isPaywallPresented) { PaywallView() }
        .onAppear { kind = FillKind(backdrop.fill) }
        .onChange(of: model.document.backdrop?.fill) { _, fill in
            if let fill { kind = FillKind(fill) }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Backdrop")
                .font(.title3.bold())
            Spacer(minLength: 0)
            Menu {
                Button("Set as Default", systemImage: store.isPro ? "star" : "lock.fill") {
                    guard store.isPro else {
                        isPaywallPresented = true
                        return
                    }
                    if model.setBackdropAsDefault() { onToast("New screenshots use this backdrop", "star.fill") }
                }
                Button("Clear Default", systemImage: "star.slash") {
                    model.clearDefaultBackdrop()
                    onToast("Default cleared", "star.slash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("More")
            .accessibilityIdentifier("backdrop.more")

            Button("Remove", role: .destructive) { model.removeBackdrop() }
                .buttonStyle(.glass)
                .accessibilityIdentifier("backdrop.remove")
            Button("Done") { model.panel = nil }
                .buttonStyle(.glassProminent)
                .accessibilityIdentifier("panel.done")
        }
    }

    private var kindBinding: Binding<FillKind> {
        Binding(
            get: { kind },
            set: { next in
                kind = next
                guard FillKind(backdrop.fill) != next, let fill = defaultFill(for: next) else { return }
                model.apply { $0.backdrop?.fill = fill }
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
                                Circle().strokeBorder(Color.accentColor, lineWidth: 2.5)
                            }
                        }
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Color \(index + 1)")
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

    private static let gradientColumns = 6

    private var gradients: some View {
        let presets = BackdropPresets.gradients
        let rows = stride(from: 0, to: presets.count, by: Self.gradientColumns).map {
            Array(presets.indices[$0..<min($0 + Self.gradientColumns, presets.count)])
        }
        return VStack(spacing: 14) {
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(rows, id: \.first) { row in
                    GridRow {
                        ForEach(row, id: \.self) { index in
                            gradientSwatch(presets[index], index: index)
                        }
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: currentGradient?.presetID)

            HStack(spacing: 10) {
                Picker(
                    "Style",
                    selection: Binding(
                        get: { currentGradient?.style ?? .linear },
                        set: { style in updateGradient { $0.style = style } })
                ) {
                    Text("Linear").tag(GradientStyle.linear)
                    Text("Mesh").tag(GradientStyle.mesh)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 200)
                .overlay(alignment: .topTrailing) { ProBadge().offset(x: 6, y: -6) }
                .accessibilityIdentifier("gradient.style")

                Spacer(minLength: 0)

                Button {
                    updateGradient { $0.swapped.toggle() }
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Swap colors")
                .accessibilityIdentifier("gradient.swap")

                Button {
                    updateGradient { $0.angle = ($0.angle + 45).truncatingRemainder(dividingBy: 360) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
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
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: start, endPoint: end))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.primary.opacity(0.12), lineWidth: 0.5)
                }
                .aspectRatio(1, contentMode: .fit)
                .padding(3)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: 2.5)
                    }
                }
                .animation(.snappy, value: angle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(preset.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("gradient.\(index)")
    }

    // MARK: Image

    private var currentWallpaper: (id: String, blur: Double)? {
        if case .wallpaper(let id, let blur) = backdrop.fill { (id, blur) } else { nil }
    }

    @ViewBuilder private var wallpapers: some View {
        let ids = BackdropPresets.wallpaperIDs
        if ids.isEmpty {
            ContentUnavailableView(
                "No Wallpapers Yet", systemImage: "photo.on.rectangle",
                description: Text("Bundled wallpapers arrive in an upcoming build."))
        } else {
            let rows = stride(from: 0, to: ids.count, by: 4).map { Array(ids[$0..<min($0 + 4, ids.count)]) }
            VStack(alignment: .leading, spacing: 16) {
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(rows, id: \.self) { row in
                        GridRow {
                            ForEach(row, id: \.self) { id in wallpaperTile(id) }
                        }
                    }
                }
                .sensoryFeedback(.selection, trigger: currentWallpaper?.id)

                SliderCell(
                    title: "Image Blur", identifier: "backdrop.slider.blur",
                    value: Binding(
                        get: { currentWallpaper?.blur ?? 0 },
                        set: { blur in
                            guard let id = currentWallpaper?.id else { return }
                            model.apply { $0.backdrop?.fill = .wallpaper(wallpaperID: id, blur: blur) }
                        }), model: model
                )
                .disabled(currentWallpaper == nil)
            }
        }
    }

    private func wallpaperTile(_ id: String) -> some View {
        let isSelected = currentWallpaper?.id == id
        return Button {
            let blur = currentWallpaper?.blur ?? 0
            model.apply { $0.backdrop?.fill = .wallpaper(wallpaperID: id, blur: blur) }
        } label: {
            Color.clear
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .overlay {
                    if let image = UIImage(named: id) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        LinearGradient(
                            colors: [Color(.systemGray4), Color(.systemGray6)], startPoint: .top, endPoint: .bottom
                        )
                        .overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
                    }
                }
                .clipShape(.rect(cornerRadius: 10, style: .continuous))
                .overlay(alignment: .bottomTrailing) { ProBadge().padding(6) }
                .padding(3)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: 2.5)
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

    private var sliders: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(GridLayout(horizontalSpacing: 20, verticalSpacing: 16))
        let isCentered = backdrop.offsetX == 0 && backdrop.offsetY == 0
        return layout {
            GridRow {
                SliderCell(
                    title: "Backdrop", identifier: "backdrop.slider.padding", value: value(\.padding), model: model)
                SliderCell(title: "Shadow", identifier: "backdrop.slider.shadow", value: value(\.shadow), model: model)
            }
            GridRow {
                SliderCell(title: "Inset", identifier: "backdrop.slider.inset", value: value(\.inset), model: model)
                Button {
                    model.apply {
                        $0.backdrop?.offsetX = 0
                        $0.backdrop?.offsetY = 0
                    }
                } label: {
                    Label("Recenter", systemImage: "scope")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.borderless)
                .disabled(isCentered)
                .gridCellAnchor(.bottomLeading)
                .accessibilityIdentifier("backdrop.recenter")
            }
            GridRow {
                SliderCell(
                    title: "Outer Radius", identifier: "backdrop.slider.outerRadius", value: value(\.outerRadius),
                    model: model)
                SliderCell(
                    title: "Inner Radius", identifier: "backdrop.slider.innerRadius", value: value(\.innerRadius),
                    model: model)
            }
        }
    }

    private var aspect: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Aspect")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Picker(
                "Aspect",
                selection: Binding(
                    get: { backdrop.aspect },
                    set: { aspect in model.apply { $0.backdrop?.aspect = aspect } })
            ) {
                ForEach(Aspect.allCases, id: \.self) { aspect in
                    Text(aspect.displayName).tag(aspect)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("backdrop.aspect")
        }
    }
}

/// A labelled 0–1 slider. A drag is one undo step; ticks at each quarter.
private struct SliderCell: View {
    let title: String
    let identifier: String
    @Binding var value: Double
    let model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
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
