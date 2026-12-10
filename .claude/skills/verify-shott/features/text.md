# Text

Adds words to the picture: opening Text adds a "Text" note at the center, picked; a tap on it types on the canvas;
the bar styles it (label, plain, outline, highlight; fonts; alignment; color; size) and a corner handle sizes and turns it.

## Sub-features

- `text.add`: opening the tool adds a placeholder note; a tap elsewhere with it open adds another.
- `text.type`: a tap on the picked note starts typing with the placeholder selected.
- `text.style`: `note.font.serif` and the other style controls.
- `text.delete`: `note.delete`; clearing all words removes the note.

## How to get to it (user POV)

- The Text tool in the dock, or "Text" in the hold menu.

## Driving it with XCUITest on CI

Preconditions: `["-fixture", "-uitest"]`; CI marks the keyboard tip as seen.
- Add: `app.openTool("text")`. Result: a note field exists; `editor.undo` enabled.
- Type: tap the note, type "Ship it", tap `note.doneTyping`. Result: the note shows the words; capture before and after.
- Style: tap `note.font.serif`. Result: selected; capture.
- Class: `TextFlowTests`.

## Gotchas

- If the keyboard's "slide to type" tip shows anyway, tap `Continue` first.
- The keyboard hides the dock; Copy must stay reachable above it (assert `export.copy` is hittable while typing).
