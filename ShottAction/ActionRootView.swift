import SwiftUI
import UIKit

struct ActionRootView: View {
    let image: CGImage
    let onDone: () -> Void

    @State private var copied = false

    var body: some View {
        NavigationStack {
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFit()
                .padding()
                .navigationTitle("Edit in Shott")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done", action: onDone)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(copied ? "Copied" : "Copy") {
                            UIPasteboard.general.image = UIImage(cgImage: image)
                            copied = true
                        }
                    }
                }
        }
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
            Button("Done", action: onDone)
                .buttonStyle(.borderedProminent)
        }
    }
}
