import SwiftUI

/// The small menu a hold on the picture opens at the finger (`EditorModel.holdMenu`): Arrow, Text, Pen, Hide area and
/// Crop, and Copy words on a word. A solid card, three to a row, so every item is within a thumb's reach of where the
/// finger held. What is picked lands on that spot. VoiceOver reaches the same tools in the dock.
struct HoldMenuView: View {
    let model: EditorModel
    let menu: EditorModel.HoldMenu

    private static let columns = 3
    private static let cell = CGSize(width: 72, height: 54)
    private static let spacing: CGFloat = 2
    private static let padding: CGFloat = 6

    /// The card's size before it is measured: three cells wide and as many rows as its items take.
    static func estimatedSize(items: Int) -> CGSize {
        let rows = CGFloat((items + columns - 1) / columns)
        return CGSize(
            width: CGFloat(columns) * cell.width + CGFloat(columns - 1) * spacing + 2 * padding,
            height: rows * cell.height + (rows - 1) * spacing + 2 * padding)
    }

    /// Where the card goes for a finger at `finger`, in a view of `area` whose lowest `cover` points are under the
    /// dock: above the finger, so the hand does not hide it, or below where there is no room above, and always whole
    /// on screen.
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
            VStack(spacing: 3) {
                Image(systemName: item.symbol)
                    .font(.system(size: 20, weight: .medium))
                    .frame(height: 24)
                Text(item.title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .dynamicTypeSize(...DynamicTypeSize.large)
            }
            .foregroundStyle(Theme.ink)
            .frame(width: Self.cell.width, height: Self.cell.height)
            .contentShape(.rect)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(item.title)
        .accessibilityIdentifier("hold.\(item.rawValue)")
    }
}
