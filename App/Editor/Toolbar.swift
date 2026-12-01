import SwiftUI

/// The four tools, as icons. They sit in the editor's one bottom bar, next to Copy.
struct EditorTools: View {
    let model: EditorModel

    var body: some View {
        HStack(spacing: 0) {
            ForEach(EditorTool.allCases) { tool in
                Button {
                    model.open(tool)
                } label: {
                    Image(systemName: tool.symbol)
                        .font(.system(size: 19, weight: .medium))
                        .frame(width: 50, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tool.title)
                .accessibilityIdentifier("tool.\(tool.rawValue)")
            }
        }
    }
}

/// Done, for the tool panels. The label takes the on-accent color, because a theme's accent can be very light.
struct PanelDoneButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Done")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.onAccent)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .accessibilityIdentifier("panel.done")
    }
}
