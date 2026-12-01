import SwiftUI

struct CropPanel: View {
    let model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Crop")
                    .font(Theme.title(.title3, weight: .bold))
                Spacer(minLength: 0)
                Button("Reset") { model.resetCrop() }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(Color.primary)
                    .disabled(!model.isCropped && model.cropAspect == .free)
                    .accessibilityIdentifier("crop.reset")
                PanelDoneButton { model.panel = nil }
            }

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(CropAspect.allCases) { aspect in
                        AspectChip(
                            aspect: aspect, ratio: aspect.ratio(for: model.document.source.pixelSize),
                            isSelected: model.cropAspect == aspect
                        ) {
                            model.setCropAspect(aspect)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .sensoryFeedback(.selection, trigger: model.cropAspect)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }
}

private struct AspectChip: View {
    let aspect: CropAspect
    let ratio: CGFloat?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                glyph
                Text(aspect.title)
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? Theme.onAccent : Color.primary)
            .background(
                isSelected ? Theme.accent : Color.primary.opacity(0.09), in: .rect(cornerRadius: 10, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("crop.aspect.\(aspect.rawValue)")
    }

    @ViewBuilder private var glyph: some View {
        if let ratio {
            let side: CGFloat = 14
            RoundedRectangle(cornerRadius: 2)
                .strokeBorder(lineWidth: 1.5)
                .frame(width: ratio >= 1 ? side : side * ratio, height: ratio >= 1 ? side / ratio : side)
                .frame(width: side, height: side)
        } else {
            Image(systemName: "crop")
                .font(.caption)
                .frame(width: 14, height: 14)
        }
    }
}
