import SwiftUI

struct TextPanel: View {
    let model: EditorModel

    @State private var showsColors = false
    @State private var showsMore = false

    var body: some View {
        ToolTray(isWide: showsColors) {
            NoteStyleOptions(model: model, showsColors: $showsColors, showsMore: showsMore, onEdit: editPicked)
            if showsMore, !showsColors {
                HStack(spacing: 8) {
                    PanelPillButton(title: "Add text") { model.addTextInView() }
                        .accessibilityIdentifier("note.add")
                    Spacer(minLength: 0)
                }
                TrayHint(text: Self.hint(hasBackdrop: model.document.backdrop != nil), identifier: "note.hint")
            }
        } actions: {
            TrayMoreButton(isOn: $showsMore, identifier: "note.more")
            if model.isEditingText {
                TrayActionButton(
                    symbol: "keyboard.chevron.compact.down", label: "Done typing", identifier: "note.doneTyping"
                ) {
                    model.finishEditingText()
                }
            } else if model.selectedText != nil {
                BarDeleteButton(identifier: "note.delete") { model.deleteSelectedText() }
            } else if !showsMore {
                TrayActionButton(symbol: "plus", label: "Add text", identifier: "note.add") { model.addTextInView() }
            }
        }
        .motion(.snappy(duration: 0.2), value: model.selectedTextID)
        .motion(.snappy(duration: 0.2), value: model.isEditingText)
        .motion(.snappy(duration: 0.2), value: showsColors)
        .motion(.snappy(duration: 0.2), value: showsMore)
    }

    /// Types in the picked note. Nil while none is picked or its words are already typed, so the row shows no Edit.
    private var editPicked: (() -> Void)? {
        guard let id = model.selectedTextID, !model.isEditingText else { return nil }
        return { model.editText(id) }
    }

    static func hint(hasBackdrop: Bool) -> String {
        hasBackdrop
            ? "Tap anywhere to add a note, on the backdrop too. Tap it again to edit, drag to move, drag its corner to size and turn."
            : "Tap to add a note. Tap it again to edit, drag to move, drag its corner to size and turn."
    }
}
