import SwiftUI

/// Sits on the image while Redact or Text is open. A drag marks an area. In Redact, a tap picks a box to delete.
struct SelectionOverlay: View {
    let model: EditorModel
    let displaySize: CGSize

    @State private var span: Span?

    private struct Span: Equatable {
        var start: CGPoint
        var end: CGPoint

        var rect: CGRect {
            CGRect(
                x: min(start.x, end.x), y: min(start.y, end.y), width: abs(start.x - end.x),
                height: abs(start.y - end.y))
        }
    }

    private var crop: PixelRect { Layout.effectiveCrop(model.document) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(Rectangle())
                .accessibilityElement()
                .accessibilityLabel(model.panel == .redact ? "Drag to hide an area" : "Drag to read an area")
                .accessibilityIdentifier("editor.selection")

            if model.panel == .redact {
                ForEach(model.document.redactions) { redaction in
                    outline(redaction.rect, isSelected: redaction.id == model.selectedRedactionID)
                }
            }
            if let span {
                marquee(span.rect)
            }
            if let pending = model.pendingSelection {
                let frame = SelectionGeometry.displayRect(pending, displaySize: displaySize, crop: crop)
                marquee(frame)
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                    .position(x: frame.midX, y: frame.midY)
            }
        }
        .frame(width: displaySize.width, height: displaySize.height, alignment: .topLeading)
        .gesture(drag)
        .allowsHitTesting(model.pendingSelection == nil)
        .sensoryFeedback(.impact(weight: .light), trigger: span == nil)
    }

    private func outline(_ rect: PixelRect, isSelected: Bool) -> some View {
        let frame = SelectionGeometry.displayRect(rect, displaySize: displaySize, crop: crop)
        return Rectangle()
            .strokeBorder(
                isSelected ? Theme.accent : Color.white.opacity(0.7),
                style: StrokeStyle(lineWidth: isSelected ? 2 : 1, dash: isSelected ? [] : [4, 3])
            )
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
    }

    private func marquee(_ frame: CGRect) -> some View {
        Rectangle()
            .fill(Theme.accent.opacity(0.2))
            .overlay { Rectangle().strokeBorder(Theme.accent, lineWidth: 1.5) }
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                span = Span(start: value.startLocation, end: value.location)
            }
            .onEnded { value in
                span = nil
                let crop = self.crop
                let rect = SelectionGeometry.pixelRect(
                    from: value.startLocation, to: value.location, displaySize: displaySize, crop: crop)
                guard let rect else {
                    if model.panel == .redact {
                        let point = SelectionGeometry.pixelPoint(value.location, displaySize: displaySize, crop: crop)
                        model.selectRedaction(at: point)
                    }
                    return
                }
                Task {
                    if model.panel == .redact {
                        await model.redact(rect)
                    } else {
                        await model.recognize(rect)
                    }
                }
            }
    }
}
