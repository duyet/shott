import SwiftUI

struct EditorToolbar: View {
    let model: EditorModel

    var body: some View {
        HStack(spacing: 0) {
            ForEach(EditorTool.allCases) { tool in
                Button {
                    model.open(tool)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tool.symbol)
                            .font(.system(size: 20, weight: .medium))
                            .frame(height: 26)
                            .overlay(alignment: .topTrailing) {
                                if !tool.isAvailable {
                                    Text("SOON")
                                        .font(.system(size: 8, weight: .heavy))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .foregroundStyle(.white)
                                        .background(Color.accentColor, in: .capsule)
                                        .fixedSize()
                                        .offset(x: 18, y: -4)
                                }
                            }
                        Text(tool.title)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .contentShape(Rectangle())
                    .foregroundStyle(
                        tool.isAvailable
                            ? AnyShapeStyle(HierarchicalShapeStyle.primary)
                            : AnyShapeStyle(HierarchicalShapeStyle.tertiary))
                }
                .buttonStyle(.plain)
                .disabled(!tool.isAvailable)
                .accessibilityIdentifier("tool.\(tool.rawValue)")
                .accessibilityLabel(tool.isAvailable ? tool.title : "\(tool.title), coming soon")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .glassEffect(.regular, in: .capsule)
    }
}
