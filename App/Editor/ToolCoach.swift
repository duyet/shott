import SwiftUI

/// A hold on a tool: its name, one line on how to use it, and a looping demo. A card on the page, not a system popover.
struct ToolCoach: View {
    let tool: EditorTool
    let dismiss: () -> Void
    @Environment(\.layoutStyle) private var layout

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture(perform: dismiss)
                .accessibilityLabel("Close")
                .accessibilityAddTraits(.isButton)

            VStack(spacing: 14) {
                CoachDemo(tool: tool)
                Text(tool.title)
                    .font(Theme.title(.title3))
                Text(tool.howTo)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .opacity(0.7)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: 300)
            .foregroundStyle(Theme.ink)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
            .padding(.horizontal, 24)
            // Above the bottom bar. On a phone on its side the bar is a rail at the side.
            .padding(.bottom, layout == .rail ? 24 : 96)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isModal)
            // The card is modal, so VoiceOver cannot reach the scrim that closes it. The escape gesture closes it.
            .accessibilityAction(.escape, dismiss)
            .accessibilityIdentifier("tool.coach")
        }
    }

    /// Where the demo's loop is, 0...1. With Reduce Motion it holds one frame that shows the gesture's result.
    static func demoPhase(at date: Date, isStill: Bool) -> Double {
        isStill ? 0.8 : date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.8) / 2.8
    }
}

/// A hand-drawn loop for the Draw demo, built by `StrokeGeometry` as a drawn line is.
private struct CoachScribble: Shape {
    func path(in rect: CGRect) -> Path {
        let marks: [(CGFloat, CGFloat)] = [
            (0, 0.7), (0.18, 0.25), (0.32, 0.8), (0.42, 0.35), (0.55, 0.2), (0.62, 0.75), (0.8, 0.3), (1, 0.55),
        ]
        let points = marks.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) }
        return Path(StrokeGeometry.path(points))
    }
}

/// A 2.8 second loop of the gesture the tool expects.
private struct CoachDemo: View {
    let tool: EditorTool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let phase = ToolCoach.demoPhase(at: timeline.date, isStill: reduceMotion)
            ZStack {
                Theme.page
                content(phase)
            }
        }
        .frame(height: 120)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityHidden(true)
    }

    @ViewBuilder private func content(_ phase: Double) -> some View {
        switch tool {
        case .backdrop:
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.Pastel.lavender.color)
                .padding(16)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.surface)
                .frame(width: 92, height: 64)
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                .offset(x: phase < 0.55 ? -70 + 70 * ease(phase / 0.55) : 0)
        case .crop:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Theme.ink, lineWidth: 1.5)
                .padding(inset(phase))
        case .redact:
            Text(verbatim: "secret")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .blur(radius: phase < 0.45 ? 0 : CGFloat((phase - 0.45) / 0.55) * 5)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .frame(width: 120 * CGFloat(min(phase / 0.4, 1)), height: 36)
        case .draw:
            // A pen writes a loop, as a finger would.
            CoachScribble()
                .trim(from: 0, to: CGFloat(ease(phase / 0.6)))
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                .frame(width: 140, height: 64)
        case .arrow:
            // An arrow grows out from its tail.
            Image(systemName: "arrow.up.right")
                .font(.system(size: 56, weight: .heavy))
                .foregroundStyle(Theme.accent)
                .scaleEffect(CGFloat(0.3 + 0.7 * ease(phase / 0.6)), anchor: .bottomLeading)
                .opacity(ease(phase / 0.2))
        case .text:
            // The words type themselves into a label.
            let words = "Look here"
            let shown = Int((ease(phase / 0.6) * Double(words.count)).rounded(.down))
            Text(verbatim: String(words.prefix(shown)))
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(minWidth: 28, minHeight: 40)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func ease(_ t: Double) -> Double {
        let c = min(max(t, 0), 1)
        return c * c * (3 - 2 * c)
    }

    private func inset(_ phase: Double) -> CGFloat {
        let t = phase < 0.5 ? phase / 0.5 : (1 - phase) / 0.5
        return 28 - 14 * CGFloat(ease(t))
    }
}
