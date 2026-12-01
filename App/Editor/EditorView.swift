import SwiftUI
import UIKit

struct EditorView: View {
    @State private var model: EditorModel
    @State private var toast: Toast?
    @State private var isConfirmingDiscard = false
    @State private var isPhotosAccessDenied = false
    @State private var successCount = 0
    @State private var failureCount = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    init(source: SourceImage) {
        _model = State(initialValue: EditorModel(source: source))
    }

    var body: some View {
        EditorCanvas(model: model)
            .background { Checkerboard().ignoresSafeArea() }
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .overlay(alignment: .top) { toastView }
            .animation(.snappy, value: model.panel)
            .sheet(item: $model.panel) { tool in
                panel(for: tool)
                    .presentationDetents([.height(tool.panelHeight), .large])
                    .presentationBackgroundInteraction(.enabled(upThrough: .height(tool.panelHeight)))
                    .presentationDragIndicator(.visible)
            }
            .paywallSheet()
            .sensoryFeedback(.success, trigger: successCount)
            .sensoryFeedback(.error, trigger: failureCount)
            .confirmationDialog("Discard your edits?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                Button("Discard Edits", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            }
            .alert("Allow Photos Access", isPresented: $isPhotosAccessDenied) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Shott needs permission to add images to your library. You can allow it in Settings.")
            }
    }

    private var topBar: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    if model.canUndo { isConfirmingDiscard = true } else { dismiss() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("editor.close")

                Spacer(minLength: 8)

                let size = model.outputSize
                Text(verbatim: "\(size.width)×\(size.height) px")
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .fixedSize()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: size)
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .accessibilityLabel(Text(verbatim: "Output size \(size.width) by \(size.height) pixels"))
                    .accessibilityIdentifier("editor.size")

                Spacer(minLength: 8)

                Button {
                    model.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .disabled(!model.canUndo)
                .accessibilityLabel("Undo")
                .accessibilityIdentifier("editor.undo")

                Button {
                    model.redo()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .disabled(!model.canRedo)
                .accessibilityLabel("Redo")
                .accessibilityIdentifier("editor.redo")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    @ViewBuilder private var bottomBar: some View {
        if let panel = model.panel {
            Color.clear
                .frame(height: panel.panelHeight)
        } else {
            GlassEffectContainer(spacing: 12) {
                VStack(spacing: 12) {
                    EditorToolbar(model: model)
                    ExportBar(model: model, onResult: handle)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder private func panel(for tool: EditorTool) -> some View {
        switch tool {
        case .backdrop:
            BackdropPanel(model: model) { message, symbol in show(Toast(message: message, symbol: symbol)) }
        case .crop:
            CropPanel(model: model)
        case .redact, .text:
            ContentUnavailableView(tool.title, systemImage: tool.symbol, description: Text("Coming soon."))
        }
    }

    @ViewBuilder private var toastView: some View {
        if let toast {
            Label(toast.message, systemImage: toast.symbol)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: .capsule)
                .padding(.top, 64)
                .transition(.move(edge: .top).combined(with: .opacity))
                .accessibilityIdentifier("toast")
        }
    }

    private func handle(_ result: ExportResult) {
        switch result {
        case .copied:
            successCount += 1
            show(Toast(message: "Copied", symbol: "checkmark.circle.fill"))
            Task {
                try? await Task.sleep(for: .milliseconds(900))
                dismiss()
            }
        case .saved:
            successCount += 1
            show(Toast(message: "Saved to Photos", symbol: "checkmark.circle.fill"))
        case .photosDenied:
            failureCount += 1
            isPhotosAccessDenied = true
        case .saveFailed:
            failureCount += 1
            show(Toast(message: "Couldn't save. Try again.", symbol: "exclamationmark.triangle.fill"))
        }
    }

    private func show(_ next: Toast) {
        withAnimation(.snappy) { toast = next }
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            if toast == next {
                withAnimation(.snappy) { toast = nil }
            }
        }
    }
}

private struct Toast: Equatable {
    let id = UUID()
    let message: String
    let symbol: String
}
