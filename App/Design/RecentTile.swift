import SwiftUI
import UIKit

struct RecentTile: View {
    let recent: RecentEdit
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
