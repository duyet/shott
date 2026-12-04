import SwiftUI
import UIKit

/// A Recent edit's thumbnail on a soft card, printed with a soft shadow. It fills the width it is offered at 3:4.
/// Home's Recent row and the editor's stack sheet both draw it.
struct RecentTile: View {
    let recent: RecentEdit
    /// Marks the edit that is open, in the editor's stack.
    var isCurrent = false
    @State private var thumbnail: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 8, style: .continuous))
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                        .padding(8)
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
