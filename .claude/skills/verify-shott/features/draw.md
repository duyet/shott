# Draw

Freehand lines on the picture or the backdrop: a pen, a marker that stays see-through over words, and an eraser. Each
line is one undo step, a tap on a line picks it for color, width and Delete, and the dock marks Draw as in use while the
edit has a line.

## Sub-features

- `draw.pen`: `draw.mode.pen` (the mode Draw opens on): one finger draws an opaque line; `editor.stroke.<n>` is each line.
- `draw.marker`: `draw.mode.marker`: a see-through highlighter; a hold on a highlighted word still opens the hold menu.
- `draw.eraser`: `draw.mode.eraser`: a drag takes away every line it touches, as one undo step.
- `draw.style`: `stroke.tint.<color>` (the row of dots); `stroke.width` is behind the tray's `draw.more`, which the eraser hides.
- `draw.pick`: a tap on a line with no tool open picks it; `stroke.delete` removes it.
- `draw.backdrop`: with a backdrop, a drag on the backdrop beside the screenshot draws there (marks are not held to the screenshot).
- `draw.inuse`: `tool.draw` value "In use".

## How to get to it (user POV)

- The Draw tool in the dock, or "Pen" in the hold menu (`hold.pen`, which opens Draw on the pen).

## Driving it with XCUITest on CI

Preconditions: `["-fixture", "-uitest", "-appearance", "light"|"dark"]`; the iPhone simulator.
- Open: `app.openTool("draw")`. Result: `editor.drawSurface` exists, `draw.mode.pen` is selected, `tool.draw` is not "In use" yet.
- Width: `app.expandOptions("draw.more")`, then `stroke.width` (a slider) exists; `app.collapseOptions("draw.more")` brings the nibs back.
- Draw: drag in `surface.frame` (the `editor.drawSurface` frame) from (0.1, 0.42) to (0.6, 0.42). Result: `editor.stroke.0` exists, `editor.undo` enabled.
- Style: tap `stroke.tint.blue` before the next drag; tap `draw.mode.marker` and wait for it to read selected.
- Erase: tap `draw.mode.eraser`, drag across a line. Result: that `editor.stroke.<n>` no longer exists and the others stay.
- Close and in use: `app.closeTool("draw")`. Result: `tool.draw` value "In use".
- Pick and delete: tap the middle of `editor.stroke.0`. Result: `stroke.delete` exists; tap it and the stroke is gone.
- Backdrop line: pick `gradient.2` in Backdrop, close it, open Draw, drag at dy 0.025 (the padding above the screenshot). Result: `editor.stroke.0` exists.
- Copy: tap `export.copy`. Result: `recent.0` exists on Home.
- Class: `DrawFlowTests` (`testDrawingWithThePenAndTheMarkerThenErasing`, `testAHoldOnAHighlightedWordStillCopiesIt`,
  `testDrawingALineOnTheBackdrop`). Run: `verify.sh launch <branch> ShottUITests/DrawFlowTests`.

## Gotchas

- Keep every drag in the upper part of the picture: the dock covers the lower part. The draw surface is the whole
  render, so with a backdrop its top few percent are the backdrop's padding, not the screenshot.
- Strokes are `editor.stroke.<index>`; count them with the `BEGINSWITH "editor.stroke."` query (`strokes(app)` in the class),
  not by probing indexes.
- The "hold copies" test reads Vision text and waits up to 40 s for `text.result`; the words it needs sit at about
  y 24% of the fixture.
- `gif-draw-0N` captures feed the website animation (`scripts/appstore_screens.py`): do not rename them.
- A highlight proves the preview only; the burn-in of marks is covered by the render unit tests, not this class.
