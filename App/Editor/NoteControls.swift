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

/// How a note looks, all inline, for the note's bar and the Text panel alike: the four styles, the five fonts and
/// the alignment, the colors and the size. A hold on a color swaps these for the fuller set of colors until one is
/// picked or Fewer colors is tapped. The bar passes `onEdit` and `onDelete`, which go after the styles.
struct NoteStyleOptions: View {
    let model: EditorModel
    @Binding var showsColors: Bool
    var onEdit: (() -> Void)?
    var onDelete: (() -> Void)?

    var body: some View {
        let (style, font, _, tint, _) = model.activeText
        VStack(spacing: 2) {
            if showsColors {
                RedactColorGrid(current: tint, prefix: "note") { picked in
                    model.chooseTextTint(picked)
                    showsColors = false
                }
                PanelPillButton(title: "Fewer colors") { showsColors = false }
                    .accessibilityIdentifier("note.fewerColors")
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
                    if let onDelete { BarDeleteButton(identifier: "note.delete", action: onDelete) }
                }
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
                RedactTintSwatches(
                    swatches: tint.arrowSwatches, current: tint, prefix: "note",
                    pick: { model.chooseTextTint($0) }, onMore: { showsColors = true })
                NoteSizeSlider(model: model)
                    .padding(.horizontal, 8)
            }
        }
        .motion(.snappy(duration: 0.2), value: style)
        .motion(.snappy(duration: 0.2), value: showsColors)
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

/// Floats next to the picked note, with everything inline and nothing to open: the styles, Edit and Delete, the
/// fonts and the alignment, the colors (a hold on one opens the fuller set) and the size. The canvas places it as it
/// places a box's bar.
struct NoteBar: View {
    let model: EditorModel
    @State private var showsColors = false
    @Environment(\.layoutStyle) private var layout

    /// The fuller set of colors is eight 44 point targets wide. Otherwise the bar is as wide as its rows of six.
    private static let gridColumns = 8
    private static let columns = 6

    var body: some View {
        let columns = showsColors ? Self.gridColumns : Self.columns
        NoteStyleOptions(
            model: model, showsColors: $showsColors,
            onEdit: {
                if let id = model.selectedTextID { model.editText(id, inPanel: layout.panelsBeside) }
            },
            onDelete: { model.deleteSelectedText() }
        )
        .frame(width: CGFloat(columns) * Theme.target)
        .padding(4)
        .floatingCard(RoundedRectangle(cornerRadius: 23, style: .continuous))
        .motion(.snappy(duration: 0.2), value: columns)
    }
}

/// The field a note's words are typed in, with its Done. It takes the focus when it appears, so the keyboard comes
/// up, and the picture follows each letter through the renderer. When the field loses the focus, the typing ends.
struct NoteTypingField: View {
    let model: EditorModel
    let onDone: () -> Void
    @FocusState private var isFocused: Bool
    /// A note still holding the placeholder opens with all of it selected, so the first letter replaces it. Any other
    /// note opens with the caret after its last word, so typing carries on from there.
    @State private var selection: TextSelection?

    private var words: Binding<String> {
        Binding(
            get: { model.document.activeImage.texts.first { $0.id == model.editingTextID }?.string ?? "" },
            set: { model.setTextString($0) }
        )
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Type your text", text: words, selection: $selection, axis: .vertical)
                .lineLimit(1...4)
                .font(.body.weight(.semibold))
                .focused($isFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .frame(minHeight: Theme.target)
                .background(Theme.softFill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityIdentifier("note.field")
            Button(action: onDone) {
                Image(systemName: "checkmark")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.page)
                    .frame(width: Theme.target, height: Theme.target)
                    .background(Theme.ink, in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel("Done typing")
            .accessibilityIdentifier("note.doneTyping")
        }
        .task {
            // A beat after the field appears, so a sheet stepping aside does not take the focus back.
            try? await Task.sleep(for: .milliseconds(150))
            isFocused = true
            try? await Task.sleep(for: .milliseconds(100))
            let text = words.wrappedValue
            selection =
                model.isEditingPlaceholder
                ? TextSelection(range: text.startIndex..<text.endIndex)
                : TextSelection(insertionPoint: text.endIndex)
        }
        .onChange(of: isFocused) { wasFocused, focused in
            if wasFocused, !focused, model.isEditingText { onDone() }
        }
    }
}
