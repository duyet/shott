import SwiftUI
import UIKit

/// A Recent edit's thumbnail on a soft card. Home's Recent row and the editor's stack sheet both draw it.
struct RecentTile: View {
    let recent: RecentEdit
    /// Marks the edit that is open, in the editor's stack.
    var isCurrent = false
    @State private var thumbnail: UIImage?

    var body: some View {
        Color.clear
            .frame(width: 92, height: 128)
            .overlay {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 5, style: .continuous))
                        .padding(10)
                }
            }
            .background(Theme.surface, in: .rect(cornerRadius: 22, style: .continuous))
            .overlay {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.accent, lineWidth: 2.5)
                }
            }
            .contentShape(.rect(cornerRadius: 22, style: .continuous))
            .task(id: recent.updatedAt) {
                let url = RecentStore.shared.thumbnailURL(recent.id)
                thumbnail = await Task.detached(priority: .utility) { UIImage(contentsOfFile: url.path) }.value
            }
    }
}
