import SwiftUI

struct HoldMenuView: View {
    let model: EditorModel
    let menu: EditorModel.HoldMenu

    private static let columns = 3
    private static let cell = CGSize(width: 72, height: 54)
    private static let spacing: CGFloat = 2
    private static let padding: CGFloat = 6

    static func estimatedSize(items: Int) -> CGSize {
        let rows = CGFloat((items + columns - 1) / columns)
        return CGSize(
            width: CGFloat(columns) * cell.width + CGFloat(columns - 1) * spacing + 2 * padding,
            height: rows * cell.height + (rows - 1) * spacing + 2 * padding)
    }

    static func frame(size: CGSize, finger: CGPoint, area: CGSize, cover: CGFloat) -> CGRect {
        let edge: CGFloat = 8
        let gap: CGFloat = 18
        let bottom = max(area.height - cover - edge, edge + size.height)
        var y = finger.y - gap - size.height
        if y < edge { y = finger.y + gap }
        y = min(max(y, edge), bottom - size.height)
        let x = min(max(finger.x - size.width / 2, edge), max(area.width - edge - size.width, edge))
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    var body: some View {
        let rows = stride(from: 0, to: menu.items.count, by: Self.columns).map {
            Array(menu.items[$0..<min($0 + Self.columns, menu.items.count)])
        }
        VStack(alignment: .leading, spacing: Self.spacing) {
            ForEach(rows, id: \.first) { row in
                HStack(spacing: Self.spacing) {
                    ForEach(row) { item in button(item) }
                }
            }
        }
        .padding(Self.padding)
        .floatingCard(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("editor.holdMenu")
    }

    private func button(_ item: EditorModel.HoldMenu.Item) -> some View {
        Button {
            Task { await model.chooseFromHoldMenu(item) }
        } label: {
            ToolLabel(symbol: item.symbol, title: item.title)
                .frame(width: Self.cell.width, height: Self.cell.height)
        }
        .buttonStyle(ToolButtonStyle())
        .accessibilityLabel(item.title)
        .accessibilityIdentifier("hold.\(item.rawValue)")
    }
}

extension View {
    /// Bring to front and Send to back as VoiceOver actions on a line, an arrow or a note of the active screenshot,
    /// each only when it would change the order, as in the hold menu.
    func markOrderActions(_ id: UUID, model: EditorModel) -> some View {
        accessibilityActions {
            if model.document.activeImage.canBringToFront(id) {
                Button(EditorModel.HoldMenu.Item.bringToFront.title) {
                    model.bringToFront(id)
                    AccessibilityNotification.Announcement("Brought to front").post()
                }
            }
            if model.document.activeImage.canSendToBack(id) {
                Button(EditorModel.HoldMenu.Item.sendToBack.title) {
                    model.sendToBack(id)
                    AccessibilityNotification.Announcement("Sent to back").post()
                }
            }
        }
    }
}
