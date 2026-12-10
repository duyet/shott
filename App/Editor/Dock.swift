import SwiftUI

/// The dock's tray at rest (docs/design/one-thumb.md): how many details are hidden, with a line about the gestures on
/// the picture, then the backdrops one tap away. With two or more screenshots the second row is their strip.
struct ReadyTray: View {
    let model: EditorModel
    @Binding var showsLayout: Bool

    private var hiddenCount: Int { model.document.images.reduce(0) { $0 + $1.redactions.count } }

    var body: some View {
        ToolTray {
            HStack(spacing: 8) {
                hiddenChip
                Text(
                    model.hasTappableWords
                        ? "Tap a word to hide it. Drag to hide an area." : "Drag on the picture to hide an area."
                )
                .font(.footnote)
                .opacity(Theme.mutedOpacity)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("ready.hint")
            }
            .frame(minHeight: Theme.target)

            if model.document.images.count > 1 {
                ImageStrip(model: model, showsLayout: $showsLayout, isCard: false)
                    .frame(minHeight: Theme.target)
            } else {
                backdrops
            }
        }
    }

    /// Opens Hide, where the boxes show their outlines.
    private var hiddenChip: some View {
        let count = hiddenCount
        return Button {
            model.toggleInDock(.redact)
        } label: {
            Label(count == 0 ? "Hide" : "\(count) hidden", systemImage: EditorTool.redact.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: Theme.target)
                .background(Theme.softFill, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(count == 0 ? "Nothing hidden" : count == 1 ? "1 detail hidden" : "\(count) details hidden")
        .accessibilityHint("Opens Hide")
        .accessibilityIdentifier("ready.hidden")
    }

    private var currentGradientID: String? {
        if case .gradient(let presetID, _, _, _)? = model.document.backdrop?.fill { presetID } else { nil }
    }

    /// None, every gradient, then the way to all backdrops. One tap sets a backdrop as one undo step.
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
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The tray behind the action row's More: Share, Save to Photos and Add a screenshot, then Recent edits and a line
/// about the gestures nothing on screen shows.
struct MoreTray<Share: View>: View {
    let model: EditorModel
    let onSave: () -> Void
    let onRecent: () -> Void
    @ViewBuilder let share: Share

    var body: some View {
        ToolTray {
            HStack(spacing: 8) {
                share
                Button(action: onSave) {
                    TrayPillLabel(title: "Save", symbol: "square.and.arrow.down")
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel("Save to Photos")
                .accessibilityIdentifier("export.save")
                if model.document.images.count == 1, model.canAddImages {
                    AddImagesButton(model: model, symbol: "photo.badge.plus")
                        .accessibilityIdentifier("editor.addImages")
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                if model.hasOtherRecentEdits {
                    Button(action: onRecent) {
                        TrayPillLabel(title: "Recent", symbol: "square.stack")
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityLabel("Recent edits")
                    .accessibilityIdentifier("editor.stack")
                }
                Text("Two-finger tap the picture to undo. Hold it for a menu at your finger.")
                    .font(.footnote)
                    .opacity(Theme.mutedOpacity)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("more.hint")
            }
            .frame(minHeight: Theme.target)
        }
    }
}

/// A symbol and a word on the soft ground, for the buttons of the More tray.
struct TrayPillLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: Theme.target)
            .background(Theme.softFill, in: .capsule)
            .contentShape(.capsule)
    }
}

/// The other recent edits in the tray, newest first, the open one outlined in the accent. A tap swaps the editor to
/// one in place.
struct RecentTray: View {
    let edits: [RecentEdit]
    let currentID: UUID?
    let onPick: (RecentEdit) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Space.gap) {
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

/// The size of the picture Copy gives, in pixels, above the picture.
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
