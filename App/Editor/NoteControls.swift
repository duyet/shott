import SwiftUI

extension TextStyle: Identifiable {
    var id: String { rawValue }

    var title: String {
        switch self {
        case .label: "Label"
        case .plain: "Plain"
        case .outline: "Outline"
        case .highlight: "Highlight"
        }
    }
}

extension TextFont: Identifiable {
    var id: String { rawValue }

    var title: String {
        switch self {
        case .rounded: "Rounded"
        case .sans: "Sans"
        case .serif: "Serif"
        case .mono: "Mono"
        case .hand: "Hand"
        }
    }

    /// "Aa" in this font for its button, at a fixed size so the bar keeps its shape at every text size.
    func glyphFont(size: CGFloat) -> Font {
        switch self {
        case .rounded: .system(size: size, weight: .heavy, design: .rounded)
        case .sans: .system(size: size, weight: .bold)
        case .serif: .system(size: size, weight: .bold, design: .serif)
        case .mono: .system(size: size, weight: .bold, design: .monospaced)
        case .hand: .custom("Noteworthy-Bold", fixedSize: size)
        }
    }
}

extension TextAlign {
    var title: String {
        switch self {
        case .leading: "Left"
        case .center: "Center"
        case .trailing: "Right"
        }
    }

    var symbol: String {
        switch self {
        case .leading: "text.alignleft"
        case .center: "text.aligncenter"
        case .trailing: "text.alignright"
        }
    }

    /// The next alignment the button steps to.
    var next: TextAlign {
        switch self {
        case .leading: .center
        case .center: .trailing
        case .trailing: .leading
        }
    }
}

/// A small "Aa" drawn the way a style draws words, so its button shows the look a note gets. `ink` is the color
/// of the drawing and `ground` the color behind it.
struct NoteStyleGlyph: View {
    let style: TextStyle
    let ink: Color
    let ground: Color

    var body: some View {
        let font = Font.system(size: 16, weight: .heavy, design: .rounded)
        Group {
            switch style {
            case .label:
                Text(verbatim: "Aa")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(ground)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(ink, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            case .plain:
                Text(verbatim: "Aa")
                    .font(font)
                    .foregroundStyle(ink)
            case .outline:
                // Hollow letters: the ink copies around a copy in the ground's color.
                ZStack {
                    ForEach(Self.edgeOffsets.indices, id: \.self) { index in
                        Text(verbatim: "Aa").font(font).foregroundStyle(ink).offset(Self.edgeOffsets[index])
                    }
                    Text(verbatim: "Aa").font(font).foregroundStyle(ground)
                }
                // One layer: the floating bar's shadow falls on each layer, and nine stacked copies drew a grey halo.
                .compositingGroup()
            case .highlight:
                Text(verbatim: "Aa")
                    .font(font)
                    .foregroundStyle(ink)
                    .padding(.horizontal, 2)
                    .background(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 2).fill(ink.opacity(0.3)).frame(height: 10)
                    }
            }
        }
        .accessibilityHidden(true)
    }

    private static let edgeOffsets: [CGSize] = [
        CGSize(width: -1.2, height: 0), CGSize(width: 1.2, height: 0), CGSize(width: 0, height: -1.2),
        CGSize(width: 0, height: 1.2), CGSize(width: -0.9, height: -0.9), CGSize(width: 0.9, height: 0.9),
        CGSize(width: -0.9, height: 0.9), CGSize(width: 0.9, height: -0.9),
    ]
}

/// A row of choices as small buttons, the current one filled ink, for the styles and the fonts.
private struct NoteChoiceRow<Choice: Identifiable & Equatable, Glyph: View>: View {
    let choices: [Choice]
    let current: Choice
    let prefix: String
    let title: (Choice) -> String
    let pick: (Choice) -> Void
    @ViewBuilder let glyph: (Choice, Bool) -> Glyph

    var body: some View {
        HStack(spacing: 2) {
            ForEach(choices) { choice in
                let isSelected = choice == current
                Button {
                    pick(choice)
                } label: {
                    glyph(choice, isSelected)
                        .frame(maxWidth: .infinity, minHeight: Theme.target)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.ink)
                            }
                        }
                        .contentShape(.rect(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel(title(choice))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("\(prefix).\(choice.id)")
            }
        }
        .motion(.snappy(duration: 0.2), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }
}

/// Steps through left, center and right. Its symbol shows the current alignment.
struct NoteAlignButton: View {
    let model: EditorModel

    var body: some View {
        let align = model.activeText.align
        Button {
            model.chooseTextAlign(align.next)
        } label: {
            Image(systemName: align.symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: Theme.target, height: Theme.target)
                .background(Theme.softFill, in: .circle)
                .contentShape(.circle)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel("Alignment")
        .accessibilityValue(align.title)
        .accessibilityIdentifier("note.align")
        .sensoryFeedback(.selection, trigger: align)
    }
}

/// Small to large, with a small and a large letter at its ends, so it needs no words. A drag on a picked note is
/// one undo step, the same way the arrow's width slider is.
struct NoteSizeSlider: View {
    let model: EditorModel

    private var size: Binding<Double> {
        Binding(
            // A note the corner handle made bigger than the slider's top shows the slider at its top, and stays as big.
            get: { min(model.activeText.size, 1) },
            set: { model.chooseTextSize($0) }
        )
    }

    var body: some View {
        HStack(spacing: 10) {
            mark("textformat.size.smaller")
            Slider(
                value: size, in: 0...1,
                onEditingChanged: { editing in
                    // While typing, the typing is the undo step the drag belongs to.
                    guard model.selectedText != nil, !model.isEditingText else { return }
                    if editing { model.beginGesture() } else { model.endGesture() }
                }
            )
            .accessibilityLabel("Text size")
            .accessibilityIdentifier("note.size")
            mark("textformat.size.larger")
        }
        .frame(minHeight: 32)
        .sensoryFeedback(.selection, trigger: Int((size.wrappedValue * 4).rounded()))
    }

    private func mark(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .accessibilityHidden(true)
    }
}

/// How a note looks, as the rows of the dock's tray: the four styles, with Edit while a note is picked, then the
/// colors. `showsMore` gives the rows behind the tray's More: the five fonts with the alignment, and the size. A hold
/// on a color, or the More colors dot, swaps the rows for the fuller set of colors until one is picked or Fewer
/// colors is tapped.
struct NoteStyleOptions: View {
    let model: EditorModel
    @Binding var showsColors: Bool
    var showsMore = false
    var onEdit: (() -> Void)?

    var body: some View {
        let (style, font, _, tint, _) = model.activeText
        if showsColors {
            RedactColorGrid(current: tint, prefix: "note") { picked in
                model.chooseTextTint(picked)
                showsColors = false
            }
            PanelPillButton(title: "Fewer colors") { showsColors = false }
                .accessibilityIdentifier("note.fewerColors")
        } else if showsMore {
            HStack(spacing: 4) {
                NoteChoiceRow(
                    choices: TextFont.allCases, current: font, prefix: "note.font", title: { $0.title },
                    pick: { model.chooseTextFont($0) }
                ) { choice, isSelected in
                    Text(verbatim: "Aa")
                        .font(choice.glyphFont(size: 17))
                        .foregroundStyle(isSelected ? Theme.page : Theme.ink)
                        .accessibilityHidden(true)
                }
                NoteAlignButton(model: model)
            }
            NoteSizeSlider(model: model)
                .padding(.horizontal, 8)
                .frame(minHeight: Theme.target)
        } else {
            HStack(spacing: 4) {
                NoteChoiceRow(
                    choices: TextStyle.allCases, current: style, prefix: "note.style", title: { $0.title },
                    pick: { model.chooseTextStyle($0) }
                ) { choice, isSelected in
                    NoteStyleGlyph(
                        style: choice, ink: isSelected ? Theme.page : Theme.ink,
                        ground: isSelected ? Theme.ink : Theme.page)
                }
                if let onEdit { editButton(onEdit) }
            }
            RedactTintSwatches(
                swatches: tint.arrowSwatches, current: tint, prefix: "note",
                pick: { model.chooseTextTint($0) }, onMore: { showsColors = true },
                showsMore: tint.arrowSwatches.count < 6)
        }
    }

    private func editButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "pencil")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: Theme.target, height: Theme.target)
                .background(Theme.softFill, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel("Edit text")
        .accessibilityIdentifier("note.edit")
    }
}
