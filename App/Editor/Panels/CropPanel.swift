import SwiftUI

/// Crop, in the dock's tray: the shapes to trim to, then a line of help. The round buttons at the edge are Rotate and
/// Reset.
struct CropPanel: View {
    let model: EditorModel

    /// Nothing to put back: the crop is whole and free.
    private var isUntouched: Bool { !model.isCropped && model.cropAspect == .free }

    var body: some View {
        ToolTray {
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
            }
            .scrollIndicators(.hidden)
            .sensoryFeedback(.selection, trigger: model.cropAspect)

            TrayHint(text: "Drag the corners to trim the picture.", identifier: "crop.hint")
        } actions: {
            TrayActionButton(symbol: "rotate.right", label: "Rotate", identifier: "crop.rotate") {
                model.rotateClockwise()
            }
            TrayActionButton(symbol: "arrow.counterclockwise", label: "Reset", identifier: "crop.reset") {
                model.resetCrop()
            }
            .disabled(isUntouched)
        }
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
