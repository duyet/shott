import SwiftUI
import UIKit

/// Recent edits, newest first, as a soft row of thumbnails. A tap reopens the edit with every setting.
/// A long press duplicates, shares or deletes it.
struct RecentRow: View {
    let model: HomeModel

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Space.gap) {
                ForEach(Array(model.recents.enumerated()), id: \.element.id) { index, recent in
                    Button {
                        model.open(recent)
                    } label: {
                        RecentTile(recent: recent)
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .contextMenu {
                        Button("Duplicate", systemImage: "plus.square.on.square") { model.duplicate(recent) }
                        Button("Share", systemImage: "square.and.arrow.up") {
                            model.share(recent)
                        }
                        Button("Delete", systemImage: "trash", role: .destructive) { model.delete(recent) }
                    }
                    .accessibilityLabel(
                        "Recent edit, \(recent.updatedAt.formatted(.relative(presentation: .named)))"
                    )
                    .accessibilityIdentifier("recent.\(index)")
                }
            }
            .padding(.horizontal, Theme.Space.page)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Theme.Space.page)
    }
}

/// The system share sheet, for a file that already exists.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
