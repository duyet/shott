import SwiftUI
import UIKit

/// Recent edits, newest first, as a grid of thumbnails under the ways in. A tap reopens the edit with every setting.
/// A long press duplicates, shares or deletes it.
struct RecentRow: View {
    let model: HomeModel

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: Theme.Space.gap)], spacing: Theme.Space.gap) {
            ForEach(Array(model.recents.enumerated()), id: \.element.id) { index, recent in
                Button {
                    model.open(recent)
                } label: {
                    RecentTile(recent: recent)
                        .overlay { loadingVeil(for: recent) }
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
                    "Recent edit \(index + 1) of \(model.recents.count), "
                        + recent.updatedAt.formatted(.relative(presentation: .named))
                )
                .accessibilityHint("Opens it with every setting. Actions: duplicate, share, delete.")
                .accessibilityIdentifier("recent.\(index)")
            }
        }
    }
}

private extension RecentRow {
    /// Dims the tile being opened and shows a small spinner on it.
    @ViewBuilder func loadingVeil(for recent: RecentEdit) -> some View {
        if model.openingRecentID == recent.id {
            ZStack {
                Theme.page.opacity(0.6)
                ProgressView()
            }
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
