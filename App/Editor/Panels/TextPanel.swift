import SwiftUI

/// Text: while it is open a tap on the image adds words there. How a note looks (style, font, alignment, color,
/// size) uses the same inline controls as the note's own bar on the image. Beside the image, the field the words are
/// typed in sits at the top, so the keyboard never covers it.
struct TextPanel: View {
    let model: EditorModel

    @State private var showsColors = false
    @Environment(\.layoutStyle) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                PanelHeader(title: Theme.headline("Add ", bold: "text")) {
                    if model.selectedText != nil {
                        PanelPillButton(title: "Delete", role: .destructive) { model.deleteSelectedText() }
                            .accessibilityIdentifier("note.delete")
                    }
                    PanelDoneButton { model.panel = nil }
                }

                // Under the image the field rides above the keyboard in the bar's place instead.
                if model.isEditingText, layout.panelsBeside {
                    NoteTypingField(model: model) { model.finishEditingText() }
                }

                NoteStyleOptions(model: model, showsColors: $showsColors)

                addButton

                Text(Self.hint(hasBackdrop: model.document.backdrop != nil))
                    .font(.footnote)
                    .opacity(Theme.mutedOpacity)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("note.hint")
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .motion(.snappy, value: model.selectedTextID)
        .motion(.snappy, value: model.isEditingText)
        .motion(.snappy, value: showsColors)
    }

    private var addButton: some View {
        Button {
            model.addTextInView()
        } label: {
            Label("Add text", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: Theme.target)
                .background(Theme.softFill, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier("note.add")
    }

    /// With a backdrop the hint says that notes can go on it too.
    static func hint(hasBackdrop: Bool) -> String {
        hasBackdrop
            ? "Tap anywhere to add a note, on the backdrop too. Tap it again to edit, drag to move, drag its corner to size and turn."
            : "Tap to add a note. Tap it again to edit, drag to move, drag its corner to size and turn."
    }
}
