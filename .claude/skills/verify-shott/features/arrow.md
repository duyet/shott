# Arrow

Points at something: a drag draws an arrow, its tray restyles it (bold, outline, line, double; color; width), handles
bend and aim it, and the dock marks Arrow as in use while the edit has one.

## Sub-features

- `arrow.draw`: with Arrow open, a drag on the picture or the backdrop draws one.
- `arrow.style`: `arrow.style.bold|outline|line|double`, `arrow.tint.<color>`; the last choice is remembered.
- `arrow.pick`: a tap on an arrow picks it again; `arrow.delete` removes it.
- `arrow.inuse`: `tool.arrow` value "In use".
- `arrow.order`: a hold on an arrow, a line or a note offers `hold.bringToFront` and `hold.sendToBack`, each only
  when it changes the order (`OneThumbTests.testAHoldOnAMarkBringsItToTheFrontOrSendsItBack`). A drag where an arrow
  brought to the front covers a note moves the arrow (`testADragOnTheOverlapMovesTheMarkBroughtToTheFront`).

## How to get to it (user POV)

- The Arrow tool in the dock, or "Arrow" in the hold menu (`hold.arrow`).

## Driving it with XCUITest on CI

Preconditions: `["-fixture", "-uitest", "-appearance", "light"|"dark"]`.
- Open: `app.openTool("arrow")`. Result: `editor.arrowSurface` exists.
- Draw: drag in `surface.frame` from (0.2, 0.42) to (0.62, 0.28). Result: `editor.arrow.0` exists, `editor.undo` enabled.
- Style: tap `arrow.style.outline`, then `arrow.tint.blue`. Result: outline is selected; capture.
- Close and in use: `app.closeTool("arrow")`. Result: `tool.arrow` value "In use".
- Class: `ArrowFlowTests`. Run: `verify.sh launch <branch> ShottUITests/ArrowFlowTests` (the proven example).

## Gotchas

- Draw both ends in the upper half of the picture: the dock covers the lower part.
- A tap on bare picture can hide a word or fold the dock; to let go of an arrow, close the tool instead.
