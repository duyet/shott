import SwiftUI

struct ActionFailedView: View {
    let onDone: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("No image found", systemImage: "photo.badge.exclamationmark")
        } description: {
            Text("Shott could not read an image from this share.")
        } actions: {
            Button("Done", action: onDone)
                .buttonStyle(.borderedProminent)
        }
    }
}
