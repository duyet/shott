import SwiftUI
import UIKit

/// The share sheet's "Edit in Shott": the same editor as the app, with its tools, backdrops and export.
/// Copy, Save and Share work as in the app, and Copy and Done keep the edit in Recent, which is the app's: settings,
/// Recent and backdrop photos live in the shared App Group.
struct ActionRootView: View {
    let source: SourceImage
    let onDone: () -> Void

    var body: some View {
        EditorView(source: source, onClose: onDone)
    }
}

/// Shown at once while the shared image loads, so a slow iCloud download is never a blank sheet with no way out.
struct ActionLoadingView: View {
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            ProgressView()
            Button(action: onCancel) {
                Text("Cancel")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.page)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 40)
                    .background(Theme.ink, in: .capsule)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("action.cancel")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Theme.ink)
        .background { Theme.page.ignoresSafeArea() }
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
