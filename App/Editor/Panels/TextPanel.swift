import SwiftUI

struct TextPanel: View {
    let model: EditorModel

    var body: some View {
        ScrollView {
            content
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelHeader(title: Theme.headline("Copy ", bold: "text")) {
                PanelDoneButton { model.panel = nil }
            }

            Text("Drag over text or a QR code, or hold a word, to copy it.")
                .font(.footnote)
                .opacity(Theme.mutedOpacity)

            Button {
                Task { await model.recognizeAll() }
            } label: {
                HStack(spacing: 8) {
                    if model.pendingSelection != nil {
                        ProgressView()
                    } else {
                        Image(systemName: "text.viewfinder")
                    }
                    Text("Copy all text")
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(EditorTool.text.pastel.color, in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(PressScaleButtonStyle())
            .disabled(model.pendingSelection != nil)
            .accessibilityIdentifier("text.copyAll")
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .padding(.bottom, 16)
    }
}
