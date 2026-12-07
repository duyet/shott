import SwiftUI

struct CropPanel: View {
    let model: EditorModel

    var body: some View {
        ScrollView {
            content
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelHeader(title: Theme.headline("Trim the ", bold: "edges")) {
                Button {
                    model.rotateClockwise()
                } label: {
                    Image(systemName: "rotate.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: Theme.target, height: Theme.target)
                        .background(Theme.softFill, in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel("Rotate")
                .accessibilityIdentifier("crop.rotate")
                PanelPillButton(title: "Reset") { model.resetCrop() }
                    .disabled(!model.isCropped && model.cropAspect == .free)
                    .opacity(!model.isCropped && model.cropAspect == .free ? 0.4 : 1)
                    .accessibilityIdentifier("crop.reset")
                PanelDoneButton { model.panel = nil }
            }

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(CropAspect.allCases) { aspect in
                        AspectChip(
                            aspect: aspect, ratio: aspect.ratio(for: model.document.activeImage.orientedSize),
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
        .padding(.top, 20)
        .padding(.bottom, 16)
    }
}

private struct AspectChip: View {
    let aspect: CropAspect
    let ratio: CGFloat?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                glyph
                Text(aspect.title)
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 14)
            .frame(minHeight: Theme.target)
            .foregroundStyle(isSelected ? Theme.page : Theme.ink)
            .background(isSelected ? Theme.ink : EditorTool.crop.pastel.color, in: .capsule)
            .contentShape(.capsule)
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
                .frame(width: 18, height: side)
        } else {
            Image(systemName: "crop")
                .font(.caption)
                .frame(width: 18, height: 14)
        }
    }
}
