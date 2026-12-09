# Marks on the canvas

Lines (pen and marker), arrows and text notes can sit on the backdrop, not only on the screenshot. Before this they
were drawn into the screenshot's own bitmap, so the crop and the card's rounded corners cut them.

## Model

- A mark stays on its `ShotImage`, in image pixels in the turned frame. Nothing in `Models.swift` changes shape: a
  point may now be negative or past the picture's size. Old `document.json` files open as before, and undo snapshots
  stay as cheap.
- The old editor never held a line's points to the picture. An old Recent whose line ran past the picture's edge now
  shows that part on the backdrop.
- So a mark on the backdrop belongs to a screenshot. It moves with that screenshot when the padding, the arrangement,
  the crop or a drag on the backdrop moves it, and stays on the content it points at. A turn turns it with the picture.

## Render

- `Renderer.render`: for each screenshot turn, crop and redactions (`burned`), then `BackdropRenderer` draws the
  backdrop and every card, then every screenshot's marks over all of them (`BackdropRenderer.render(overlay:)`), in
  document order: markers, pens, arrows, then text. A mark is drawn above every screenshot, also one that overlaps
  its own in a cascade.
- Each point goes through its screenshot's `Placement` (`Renderer.canvasPoint(of:at:)`, the card's tilt included),
  then the output scale. Lines, edges and shadows are sized in output pixels (`MarkRenderer.draw`), never by
  scaling the context, since Core Graphics draws a shadow in device space. A note's turn adds the card's tilt.
- The marks are drawn into the canvas context itself, inside the backdrop's rounded corners. There is no second
  canvas-size bitmap, so peak memory is no higher than before (the canvas plus a marked copy of the shot). An arrow's
  or a note's shadow layer is now bounded by the canvas instead of the shot.
- Redactions stay per screenshot, burned into its pixels and cut by the crop.
- One screenshot and no backdrop keeps the old path: the canvas is the crop, so a mark past the edge is cut there.
  The marks are drawn into the shot's bitmap at the output size, as before.

## Pixel differences

- A document with no marks renders byte for byte as before (`GoldenRenderTests` `plain`, `bare-small`).
- A document with marks and no backdrop, one screenshot, renders as before (`bare-small`).
- With a backdrop or several screenshots, a mark wholly inside its screenshot lands on the same pixels at full size:
  the card is drawn 1:1 at a whole-pixel origin, and blending the mark over it on the canvas gives the bytes that
  blending it into the shot's bitmap gave. These things can differ:
  - Scaled renders (a preview, `marked-small`): the marks used to be drawn into a bitmap of the card's rounded size,
    then resampled into the card's fractional rectangle with the shot. Now the shot alone is resampled and the marks
    are drawn sharp at the output size.
  - The card's rounded corners and the crop edge no longer cut a mark, and a mark's own shadow or edge can now spill
    past the screenshot.
  - The inset margin takes the median color of the screenshot's edge. It is read from the shot without its marks
    now, so a mark on the edge no longer tints the margin.
  - A screenshot that has transparent pixels no longer casts a shadow for the marks on them.
- So `GoldenRenderTests` `marked` and `marked-small` (and `solid`, whose note sits wholly inside) may move for these
  reasons. Their fingerprints are taken again from the first CI run of this change, which prints each as
  `golden <name>=...`. `plain` and `bare-small` must not move.

## Editor

- `StrokeOverlay`, `ArrowOverlay` and `NoteOverlay` already cover the whole render, so a touch on the backdrop maps
  through the active screenshot's place into its turned frame, with no clamp. The live line is no longer cut at the
  picture's edge.
- Arrow points and note centers are kept on the canvas (`EditorModel.canvasBounds`, `onCanvas`), not on the crop,
  so a handle never leaves the screen. A tilted card's canvas is the upright box around it.
- A note's size is held to what fits the canvas (`clampedTextSize`); with no backdrop and one screenshot that is
  the visible picture, as before.
- A touch on a mark of the active screenshot that lies over another screenshot keeps the active one, so the mark can
  be picked. Only the active screenshot's marks take touches, as before.
- A redaction box still clamps to the screenshot.

## Analytics

- `mark_added` with `kind` (pen, marker, arrow, note) and `place` (image, backdrop): whether the mark starts on the
  screenshot (its first point, an arrow's start, a note's center inside the crop). It answers whether people use
  the backdrop for marks at all. The note the Text tool opens with is Shott's own, so it is not counted.

## Tests

- `CanvasMarksTests`: a line, an arrow and a note on the backdrop render there; a line keeps its place on the
  screenshot when the padding changes; a line of one screenshot that runs over the next one in a row is drawn over
  it; an old saved edit with a line past the edge opens and shows it; `mark_added` events; the canvas limits for
  arrows and notes.
- UI: `DrawFlowTests.testDrawingALineOnTheBackdrop`, capture "Draw-on-backdrop".
