import SwiftUI
import UIKit

/// Recent edits, newest first. A tap reopens the edit with every setting. A long press duplicates, shares or deletes.
struct RecentGrid: View {
    let model: HomeModel
    let authorize: @MainActor (ShotDocument) -> Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.Space.gap), count: 2)

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.Space.gap) {
            ForEach(Array(model.recents.enumerated()), id: \.element.id) { index, recent in
                Button {
                    model.open(recent)
                } label: {
                    RecentTile(recent: recent, pastel: Self.pastels[index % Self.pastels.count])
                }
                .buttonStyle(PressScaleButtonStyle())
                .contextMenu {
                    Button("Duplicate", systemImage: "plus.square.on.square") { model.duplicate(recent) }
                    Button("Share", systemImage: "square.and.arrow.up") {
                        model.share(recent, authorize: authorize)
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) { model.delete(recent) }
                }
                .accessibilityLabel(
                    "Recent edit, \(recent.updatedAt.formatted(.relative(presentation: .named)))"
                )
                .accessibilityIdentifier("recent.\(index)")
            }
        }
    }

    private static let pastels: [Theme.Pastel] = [.lavender, .mustard, .mint, .blush, .sky, .sage]
}

/// A pastel card with the rendered edit inside, and the small round arrow every tappable card carries.
private struct RecentTile: View {
    let recent: RecentEdit
    let pastel: Theme.Pastel
    @State private var thumbnail: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(171.0 / 214.0, contentMode: .fit)
            .overlay {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 8, style: .continuous))
                        .shadow(color: .black.opacity(0.18), radius: 6, y: 4)
                        .padding(.vertical, 20)
                        .padding(.horizontal, 26)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.bold))
                    .frame(width: 34, height: 34)
                    .background(Theme.ink.opacity(0.1), in: .circle)
                    .padding(14)
                    .accessibilityHidden(true)
            }
            .card(pastel.color)
            .contentShape(.rect(cornerRadius: Theme.Radius.card, style: .continuous))
            .task(id: recent.updatedAt) {
                let url = RecentStore.shared.thumbnailURL(recent.id)
                thumbnail = await Task.detached(priority: .utility) { UIImage(contentsOfFile: url.path) }.value
            }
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
