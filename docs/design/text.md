# Text

A text note puts words on a screenshot: a label that says what to look at. It is drawn over the arrows, unless one is
brought to the front (`docs/design/canvas-marks.md`, "Order"), and exported with the picture.

## Now

Where an older section below disagrees, this section wins.

- Opening the Text tool adds a note holding the placeholder "Text" at the visible center and starts typing in it at once: the keyboard is up and the placeholder is selected, so typing replaces it. A tap on the image or the backdrop with Text open adds another there.
- While the words are typed the six tools step aside, and the action row and the tray ride above the keyboard, so Copy stays one tap away. The tray's edge has the button that puts the keyboard away (`note.doneTyping`).
- Adding a note is one undo step and editing its words another. Clearing all the words removes the note. A note never edited keeps "Text" and is exported.
- A note's size is a share of the picture's short side: 0...1 is the slider's span, and the corner handle takes it up to letters as tall as the picture, held to what fits the canvas, backdrop included.
- The tray shows the picked note's styles, Edit, the color dots and Delete, with the fonts, the alignment and the size slider behind More. Text shows the same controls (`NoteStyleOptions`). The last choices are remembered.
- `MarkRenderer` draws strokes, arrows then text in one pass.

## Where it lives

- Text is the third tool on the bar, after Arrow and before Hide: Backdrop, Arrow, Text, Hide, Crop, then the wand and
  Copy. Its pastel is sky, the one no other tool used.
- Five tools, the wand and Copy with its word do not fit a 375 to 402 point phone upright. The bar picks with
  `ViewThatFits`: Copy with its word where there is room (a Pro Max, an iPad), the ink circle with the symbol alone
  otherwise. Its label stays "Copy".
- Copying words out of the picture stays a hold on a word with no panel open. A hold on a note picks the note instead.
- The loop with a note is open, Text (a placeholder note appears), tap the note, type, Done, Copy: five taps and the
  typing. A note nobody edits keeps its placeholder and is exported.

## Gestures

- Opening the Text tool adds a note whose words are the placeholder "Text" at the center of the visible picture, in the
  last remembered look. It is picked and no keyboard opens, so it can be moved and styled first. One undo step.
  Opening the tool again while a note is picked adds nothing.
- Text tool open: a tap on the bare image adds another placeholder note there, picked, with no keyboard. "Add text"
  in the panel adds one in the middle of the picture for people who do not tap the image.
- With the tool open or with no panel open, a tap on a note picks it, a tap on the picked note edits its words (the
  whole placeholder is selected, so the first letter replaces it), and a drag moves it. A double tap stays the canvas
  zoom.
- The picked note shows its turned box in coral and one handle on its bottom trailing corner (white with a coral ring,
  like a box's corners). The dot stays small. Its touch area is 44 points and sits a little outward of the corner, so a small
  note keeps its center free, and a tap on it edits the note. The handle's distance from the center sets the size and its angle the turn, both at once.
  The size follows the finger continuously, with no steps. Only the turn snaps: within 4 degrees of upright it snaps
  upright with a selection tap.
- Size has two limits and nothing else: a small minimum (letters 2% of the picture's short side) and the picture
  (the turned box never grows past the canvas, backdrop included, `TextNoteLayout.largestSize`; the hard ceiling is letters as
  tall as the short side, `TextNoteLayout.maxSize`). Pinching the picked note is not used, so a pinch stays the canvas
  zoom.
- The center stays on the canvas, so the note stays in reach. A note can sit on the backdrop
  (`docs/design/canvas-marks.md`). Two fingers pan and pinch.

## Typing

- The words are typed on the canvas, in the note itself (owner, 2026-12-09), after a tap on the picked note (or
  Edit). `NoteTextEditor` puts a `UITextView` right over the note: centered on it, turned with it, as big as its box
  (plus room on the side the words grow to, so a new letter never wraps a line), with the renderer's font at the
  note's size on screen, a line as tall as the font's ascent and descent, the same gap between lines, the style's
  padding and the note's alignment (`TextNoteLayout`). Its letters are clear. The note is lifted off the preview
  for the whole typing (`docs/design/canvas-marks.md`, "Lifted marks"), and its own layer under the text view draws
  the words with the renderer, in every style, so the look while typing is the exported look and nothing jumps when
  the typing starts or ends. The text view shows the caret, the selection and the marked text of a composing
  keyboard. The caret takes the words' color with a thin contrasting halo, so it shows on light and dark pictures,
  and keeps its width at any zoom.
- The box grows with each letter, and Return starts a new line. The corner handle still sizes and turns the note
  while it is typed in; the size is part of the typing's undo step. A double tap on the note selects a word and does
  not zoom.
- The canvas sits above the keyboard, so the fitted picture already shows the note there. Zoomed in, the picture pans
  until the note's box is on screen (centered when it is bigger), and pans back when the typing ends.
- Under the image (an iPhone upright) a slim card with Done takes the bar's place and rides above the keyboard, and
  the Text panel's sheet steps aside while the typing lasts, so the picture keeps the room. Beside the image (an iPhone
  on its side, an iPad) Done sits at the top of the Text panel, which opens if it was closed.
- A letter draws the note's layer alone and never renders the whole picture. When the typing ends the preview
  renders once with the note, so what is typed is what Copy exports.
- Done, a tap away from the note, the keyboard going away, picking anything else, another tool, Undo and Copy all
  end the typing. Under the image, Done shows the note with its bar, where it is styled.
- Adding a note is one undo step. Editing its words is one more, however many letters. Clearing all the words while
  editing removes the note as that step, so no empty note is left, and Undo brings the words back.

## Controls

- `NoteBar` floats next to the picked note when no panel is open, placed with the same code as `RedactionBar` and
  `ArrowBar`, with the same grab handle. It hides while the note moves and while it is typed in, when the typing's Done holds its place.
- Row one: the four styles as "Aa" drawn in that style, the current one filled ink, then Edit and Delete. Row two: the
  five fonts as "Aa" in each font, then an alignment button that steps left, center, right and shows the current one.
  Row three: five color dots (coral, yellow, blue, black, white) and a More colors dot that opens `RedactPalette`
  (#37); a hold on a dot opens it too. Row four: a size slider with a small and a large letter at its ends, for quick
  sizes. A note the handle made bigger than the slider's top shows the slider at its top and keeps its size until the
  slider is moved.
- The Text panel is a single-detent sheet on `Theme.page` with the same controls (`NoteStyleOptions`), "Add text",
  Delete for the picked note and an ink Done.
- Picking a note lets go of a box or an arrow, and the other way round, so one bar shows at a time.

## Styles

- Label (default): a rounded pill in the tint with the words in ink or white, whichever reads on it. Reads on any
  screenshot.
- Plain: the words in the tint over a thin contrasting edge and a soft shadow, as arrows are drawn.
- Outline: tinted letters inside a heavy contrasting edge, like a sticker.
- Highlight: a marker band in the tint at 45% behind each line, the words in ink (white on a dark band).
- Fonts are Apple's own: SF Rounded heavy, SF bold, New York bold, SF Mono bold and Noteworthy bold for hand. No font is
  bundled.
- The size maps to a share of the picture's short side, so a note scales with the image and survives a crop: 0...1 is
  letters 2% to 12% of it (the slider's span), and a bigger size keeps growing the same way, up to 100%. Lines break
  only where the words have a new line.

## Data and render

- `TextNote` in `Models.swift`: id, the words, a center in image pixels in the turned frame, a size (above 1 when the handle made it bigger than the slider), a turn in radians,
  a style, a font, an alignment and a `RedactTint`. `ShotDocument.texts` defaults to empty for older Recents.
- `TextNoteLayout` places the lines, the pill or bands and the box, and turns the box's corners into the picture. The
  renderer, the hit test, the outline, the handle and the bar's placement all read it, so they cannot disagree.
- `TextNoteRenderer` draws a note with CoreText, so emoji keep their colors. `MarkRenderer` draws arrows then text in
  one pass over every card, so `Renderer.render` is turn, crop, redactions, backdrop and cards, then arrows and text.
  The crop shifts a note but no longer cuts it, and a smaller decode scales its center.
- A turn of the picture moves the center and keeps the words upright.
- The last style, font, alignment, color and size are kept in `SharedContainer.defaults` (`SettingKey.textStyle`,
  `textFont`, `textAlign`, `textTint`, `textSize`). Reset editor choices clears them.

## Captures

The UI tests (`UITests/TextFlowTests.swift`) attach `1 Label panel` (the placeholder just after Text opens),
`Label typing` and `Text-typing-inline` (the words typed on the note, the keyboard up), `2 Label added` (the store slide and site crop), `Label style ...`, the `gif-label-NN` frames and
`Label-large`, a placeholder dragged by its corner handle to well past the slider's top.

## Accessibility

- Every control is a 44 point target with a label. Style and font buttons read their name and the selected trait.
- Each note is one VoiceOver element ("Text 1 of 2: Look here", its style and color). A swipe up or down sizes it, its
  actions move it, Edit types in it and Delete removes it. "Add text" adds one with no tap on the image.
- While a note is typed in, its text view is a VoiceOver text field ("Text on the picture") that reads and edits the
  words. Its font is the picture's, so Dynamic Type never changes the note's size on the canvas.
- The slider's end marks are symbols at a fixed size, so Dynamic Type cannot clip them. The panel scrolls at large
  sizes.
