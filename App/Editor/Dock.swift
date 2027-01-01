import SwiftUI

/// The dock's tray at rest (docs/design/one-thumb.md): how many details are hidden, the way back to the other
/// recent edits, then the backdrops one tap away. With two or more screenshots the second row is their strip.
struct ReadyTray: View {
    let model: EditorModel
    @Binding var showsLayout: Bool
    let onRecent: () -> Void

    private var hiddenCount: Int { model.document.images.reduce(0) { $0 + $1.redactions.count } }

    var body: some View {
        ToolTray {
            HStack(spacing: 8) {
                // The chips are measured first and the backdrops scroll in what is left, or the count is cut short.
                hiddenChip.layoutPriority(1)
                if model.hasOtherRecentEdits {
                    recentChip.layoutPriority(1)
                }
                if model.document.images.count == 1 {
                    backdrops
                }
            }
            .frame(minHeight: Theme.target)

            if model.document.images.count > 1 {
                ImageStrip(model: model, showsLayout: $showsLayout, isCard: false)
                    .frame(minHeight: Theme.target)
            }
        }
    }

    private var hiddenChip: some View {
        let count = hiddenCount
        return Button {
            model.toggleInDock(.redact)
        } label: {
            Label(count == 0 ? "Hide" : "\(count) hidden", systemImage: EditorTool.redact.symbol)
        }
        .buttonStyle(CapsuleButtonStyle())
        .accessibilityLabel(count == 0 ? "Nothing hidden" : count == 1 ? "1 detail hidden" : "\(count) details hidden")
        // The line that used to sit beside the chip, kept where VoiceOver reads it and a UI test can wait on it.
        .accessibilityValue(
            model.hasTappableWords ? "Tap a word to hide it. Drag to hide an area." : "Drag to hide an area."
        )
        .accessibilityHint("Opens Hide")
        .accessibilityIdentifier("ready.hidden")
    }

    private var recentChip: some View {
        Button(action: onRecent) {
            Label("Recent", systemImage: "square.stack")
        }
        .buttonStyle(CapsuleButtonStyle())
        .accessibilityLabel("Recent edits")
        .accessibilityIdentifier("ready.recent")
    }

    private var currentGradientID: String? {
        if case .gradient(let presetID, _, _, _)? = model.document.backdrop?.fill { presetID } else { nil }
    }

    private var currentWallpaperID: String? {
        if case .wallpaper(let wallpaperID, _)? = model.document.backdrop?.fill { wallpaperID } else { nil }
    }

    private var backdrops: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                swatch(isSelected: model.document.backdrop == nil) {
                    Theme.softFill.overlay { Image(systemName: "circle.slash").foregroundStyle(Theme.ink) }
                } action: {
                    model.removeBackdrop()
                }
                .accessibilityLabel("No backdrop")
                .accessibilityIdentifier("ready.backdrop.none")

                // The pictures come before the colors, as in the Backdrop tray's row.
                ForEach(BackdropPresets.wallpaperIDs, id: \.self) { id in
                    swatch(isSelected: currentWallpaperID == id) {
                        Color.clear.overlay { WallpaperThumbnail(id: id) }
                    } action: {
                        model.chooseBackdropWallpaper(id)
                    }
                    .accessibilityLabel(id.replacingOccurrences(of: "-", with: " ").capitalized)
                    .accessibilityIdentifier("ready.wallpaper.\(id)")
                }

                ForEach(Array(BackdropPresets.gradients.enumerated()), id: \.element.id) { index, preset in
                    swatch(isSelected: currentGradientID == preset.id) {
                        LinearGradient(
                            colors: preset.colors.map { Color(rgba: $0) }, startPoint: .top, endPoint: .bottom)
                    } action: {
                        model.chooseBackdropGradient(preset.id)
                    }
                    .accessibilityLabel(preset.name)
                    .accessibilityIdentifier("ready.gradient.\(index)")
                }

                swatch(isSelected: false) {
                    Theme.softFill.overlay { Image(systemName: "ellipsis").foregroundStyle(Theme.ink) }
                } action: {
                    model.toggleInDock(.backdrop)
                }
                .accessibilityLabel("All backdrops")
                .accessibilityIdentifier("ready.backdrop.all")
            }
            .padding(.horizontal, 3)
        }
        .scrollIndicators(.hidden)
        .frame(height: Theme.target)
        .sensoryFeedback(.selection, trigger: model.document.backdrop?.fill)
    }

    private func swatch<Fill: View>(
        isSelected: Bool, @ViewBuilder fill: () -> Fill, action: @escaping () -> Void
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.swatch, style: .continuous)
        return Button(action: action) {
            fill()
                .frame(width: 38, height: 38)
                .clipShape(shape)
                .overlay { shape.strokeBorder(Theme.ink.opacity(0.12), lineWidth: 0.5) }
                .padding(3)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: Theme.Radius.swatch + 3, style: .continuous)
                            .strokeBorder(Theme.accent, lineWidth: 2.5)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct RecentTray: View {
    let edits: [RecentEdit]
    let currentID: UUID?
    let onPick: (RecentEdit) -> Void
    let onClose: () -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Space.gap) {
                Button(action: onClose) {
                    Label("Recent", systemImage: "square.stack")
                }
                .buttonStyle(CapsuleButtonStyle(isOn: true))
                .accessibilityLabel("Close recent edits")
                .accessibilityIdentifier("ready.recent")
                ForEach(Array(edits.enumerated()), id: \.element.id) { index, edit in
                    Button {
                        onPick(edit)
                    } label: {
                        RecentTile(recent: edit, isCurrent: edit.id == currentID)
                            .frame(width: 70)
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityLabel(
                        edit.id == currentID
                            ? "Open edit"
                            : "Recent edit, \(edit.updatedAt.formatted(.relative(presentation: .named)))"
                    )
                    .accessibilityAddTraits(edit.id == currentID ? .isSelected : [])
                    .accessibilityIdentifier("stack.\(index)")
                }
            }
            .padding(.horizontal, TrayMetrics.padding)
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Recent edits")
    }
}

struct OutputSizeLabel: View {
    let size: PixelSize

    var body: some View {
        Text(verbatim: "\(size.width) × \(size.height)")
            .font(.caption2.weight(.medium).monospacedDigit())
            .foregroundStyle(Theme.ink.opacity(Theme.mutedOpacity))
            .contentTransition(.numericText())
            .motion(.snappy, value: size)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            // A zoomed picture can run under the label, so it keeps a ground of its own.
            .background(Theme.page.opacity(0.85), in: .capsule)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .allowsHitTesting(false)
            .accessibilityLabel(Text(verbatim: "Output size \(size.width) by \(size.height) pixels"))
            .accessibilityIdentifier("editor.size")
    }
}
