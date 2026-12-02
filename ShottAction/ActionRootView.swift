import SwiftUI
import UIKit

/// The share sheet's "Edit in Shott": the same editor as the app, with its tools, backdrops, Pro gate and export.
/// Copy, Save and Share work as in the app. Recent is left out, because this extension's files are not the app's.
struct ActionRootView: View {
    let source: SourceImage
    let onDone: () -> Void

    @State private var store = PurchaseStore()

    var body: some View {
        EditorView(source: source, recents: nil, onClose: onDone)
            .environment(store)
            .paywallSheet()
    }
}

struct ActionFailedView: View {
    let onDone: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("No image found", systemImage: "photo.badge.exclamationmark")
        } description: {
            Text("Shott could not read an image from this share.")
        } actions: {
            Button(action: onDone) {
                Text("Done")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.page)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 40)
                    .background(Theme.ink, in: .capsule)
            }
            .buttonStyle(PressScaleButtonStyle())
        }
        .foregroundStyle(Theme.ink)
        .background { Theme.page.ignoresSafeArea() }
    }
}
