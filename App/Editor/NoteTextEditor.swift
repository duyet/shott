import SwiftUI
import UIKit

/// The text view a note's words are typed in, right over the note on the canvas (docs/design/text.md, "Typing"). Its
/// letters are clear: the note's own layer under it (`LiftedMarkView`) draws the words as the export does, in every
/// style, so nothing jumps when the typing starts or ends. The view takes the keys and shows the caret, the selection
/// and the words to VoiceOver. It lays the words out with the renderer's font, line height, line gap, padding and
/// alignment (`TextNoteLayout`), so the caret sits on the drawn letters. It is sized in the canvas's own points,
/// before the zoom, and the note's turn is applied around it. Dynamic Type never changes it: the words are the
/// picture's.
struct NoteTextEditor: UIViewRepresentable {
    let note: TextNote
    /// The picture's short side in pixels, which sets how big the words are.
    let shortSide: Double
    /// Display points per image pixel, before the canvas zoom.
    let scale: CGFloat
    /// The canvas zoom. The caret is drawn thinner by it, so it keeps its width on screen.
    let zoom: CGFloat
    /// The note still holds the placeholder: all of it is selected, so the first letter replaces it. Otherwise the
    /// caret goes after the last word.
    let selectsAll: Bool
    let onChange: (String) -> Void
    let onEnd: () -> Void

    /// Room past the box on each side, in font sizes, so a new letter never wraps a line before the box grows.
    private static let slack: CGFloat = 2

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> NoteTextView {
        let view = NoteTextView(frame: .zero, textContainer: nil)
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.isScrollEnabled = false
        view.clipsToBounds = false
        view.textContainer.lineFragmentPadding = 0
        view.adjustsFontForContentSizeCategory = false
        // A halo around the caret and the selection, so they show on a light and a dark picture. The letters are
        // clear, so they cast none.
        view.layer.shadowOpacity = 1
        view.layer.shadowRadius = 1
        view.layer.shadowOffset = .zero
        view.accessibilityLabel = "Text on the picture"
        view.accessibilityIdentifier = "note.field"
        context.coordinator.onChange = onChange
        context.coordinator.onEnd = onEnd
        apply(to: view, coordinator: context.coordinator)
        context.coordinator.focus(view, selectsAll: selectsAll)
        return view
    }

    func updateUIView(_ view: NoteTextView, context: Context) {
        context.coordinator.onChange = onChange
        context.coordinator.onEnd = onEnd
        apply(to: view, coordinator: context.coordinator)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: NoteTextView, context: Context) -> CGSize? {
        metrics.size
    }

    static func dismantleUIView(_ view: NoteTextView, coordinator: Coordinator) {
        // The typing has ended, so its end must not end it again.
        coordinator.onEnd = {}
        view.delegate = nil
    }

    /// Puts the note's words and look on the view. Words that are being composed (marked text, as a Vietnamese or a
    /// Japanese keyboard writes them) are left alone, or the composing would break.
    private func apply(to view: NoteTextView, coordinator: Coordinator) {
        let metrics = self.metrics
        view.caretScale = zoom
        view.textContainerInset = metrics.inset
        view.tintColor = metrics.caret
        view.layer.shadowColor = metrics.halo.cgColor
        guard view.markedTextRange == nil else { return }
        view.typingAttributes = metrics.attributes
        guard view.text != note.string || coordinator.look != metrics.look else { return }
        let selected = view.selectedRange
        view.attributedText = NSAttributedString(string: note.string, attributes: metrics.attributes)
        let length = (note.string as NSString).length
        let location = min(selected.location, length)
        view.selectedRange = NSRange(location: location, length: min(selected.length, length - location))
        view.typingAttributes = metrics.attributes
        coordinator.look = metrics.look
    }

    // MARK: Metrics

    /// What sets where the words fall, so a change of any of it lays them out again.
    struct Look: Equatable {
        let font: TextFont
        let fontSize: CGFloat
        let align: TextAlign
        let style: TextStyle
    }

    private struct Metrics {
        let size: CGSize
        let inset: UIEdgeInsets
        let attributes: [NSAttributedString.Key: Any]
        let caret: UIColor
        let halo: UIColor
        let look: Look
    }

    /// `TextNoteLayout` in display points: the same font at the same share of the picture, a line as tall as its
    /// ascent and descent with the same gap between lines, and the same padding. The view is the note's box widened by
    /// the slack, and the words keep to the box: from its leading edge, to its trailing edge, or around its middle.
    /// A short note's box is smaller than a finger, so the view is never smaller than one touch target on screen. The
    /// room it gains is clear and shared around the box, so nothing looks larger and the caret stays on the letters.
    private var metrics: Metrics {
        let layout = TextNoteLayout(note, shortSide: shortSide)
        let fontSize = layout.fontSize * scale
        let font = TextNoteLayout.uiFont(note.font, size: fontSize)
        let ascent = CTFontGetAscent(font as CTFont)
        let descent = CTFontGetDescent(font as CTFont)
        let padding = TextNoteLayout.padding(note.style, fontSize: layout.fontSize)
        let pad = CGSize(width: padding.width * scale, height: padding.height * scale)
        let slack = Self.slack * fontSize
        let box = CGSize(width: layout.box.width * scale + 2 * slack, height: layout.box.height * scale)
        let target = Theme.target / max(zoom, 1)
        let room = CGSize(width: max(target - box.width, 0) / 2, height: max(target - box.height, 0) / 2)
        let top = pad.height + room.height
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = ascent + descent
        paragraph.maximumLineHeight = ascent + descent
        paragraph.lineSpacing = fontSize * 0.08
        let inset: UIEdgeInsets
        switch note.align {
        case .leading:
            paragraph.alignment = .left
            inset = UIEdgeInsets(top: top, left: slack + pad.width + room.width, bottom: 0, right: 0)
        case .center:
            paragraph.alignment = .center
            inset = UIEdgeInsets(top: top, left: pad.width + room.width, bottom: 0, right: pad.width + room.width)
        case .trailing:
            paragraph.alignment = .right
            inset = UIEdgeInsets(top: top, left: 0, bottom: 0, right: slack + pad.width + room.width)
        }
        let tint = note.tint.rgb
        let words: UInt32 =
            switch note.style {
            case .label: ArrowRenderer.contrast(of: tint)
            case .plain, .outline: tint
            case .highlight: TextNoteRenderer.highlightInk(on: tint)
            }
        return Metrics(
            size: CGSize(width: box.width + 2 * room.width, height: box.height + 2 * room.height),
            inset: inset,
            attributes: [.font: font, .paragraphStyle: paragraph, .foregroundColor: UIColor.clear],
            caret: Self.color(words), halo: Self.color(ArrowRenderer.contrast(of: words)),
            look: Look(font: note.font, fontSize: fontSize, align: note.align, style: note.style))
    }

    private static func color(_ rgb: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }

    // MARK: Coordinator

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var onChange: (String) -> Void = { _ in }
        var onEnd: () -> Void = {}
        /// The look the view's words were last laid out with.
        var look: Look?

        /// Takes the focus a beat after the view appears, so a sheet stepping aside does not take it back, then
        /// selects the placeholder or puts the caret after the last word. A view not on screen yet, or one that cannot
        /// take the focus yet, is tried again for about a second.
        func focus(_ view: UITextView, selectsAll: Bool) {
            Task { @MainActor [weak view] in
                try? await Task.sleep(for: .milliseconds(150))
                for _ in 0..<10 {
                    guard let view else { return }
                    if view.window != nil, view.isFirstResponder || view.becomeFirstResponder() {
                        let length = ((view.text ?? "") as NSString).length
                        view.selectedRange =
                            selectsAll ? NSRange(location: 0, length: length) : NSRange(location: length, length: 0)
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(100))
                }
            }
        }

        func textViewDidChange(_ textView: UITextView) {
            onChange(textView.text ?? "")
        }

        /// The keyboard went away: the typing ends, as Done ends it.
        func textViewDidEndEditing(_ textView: UITextView) {
            onEnd()
        }
    }
}

/// A text view whose caret keeps its width on screen at any canvas zoom.
final class NoteTextView: UITextView {
    var caretScale: CGFloat = 1

    override func caretRect(for position: UITextPosition) -> CGRect {
        var rect = super.caretRect(for: position)
        let width = max(rect.width / max(caretScale, 1), 0.5)
        rect.origin.x += (rect.width - width) / 2
        rect.size.width = width
        return rect
    }
}
