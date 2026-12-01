import SwiftUI

struct TextPanel: View {
    let model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Text")
                    .font(Theme.title(.title3, weight: .bold))
                Spacer(minLength: 0)
                PanelDoneButton { model.panel = nil }
            }

            Text("Drag over text or a QR code to copy it.")
                .font(.footnote)
                .foregroundStyle(.secondary)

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
                .frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(Color.primary)
            .disabled(model.pendingSelection != nil)
            .accessibilityIdentifier("text.copyAll")
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
