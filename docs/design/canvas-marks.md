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
  each screenshot's order (`ShotImage.marks`, section "Order"): by default markers, pens, arrows, then text. A mark is drawn above every screenshot, also one that overlaps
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

## Order

TestFlight report #50 asked to bring a mark to the front or send it to the back. Marks were drawn by kind, so an arrow
could never lie over a note.

- `ShotImage.markOrder` (and `ImageState.markOrder` in `document.json`) holds the ids of the lines, arrows and notes
  bottom to top. It is empty until a mark is reordered, and an edit saved before it existed opens with it empty.
- `ShotImage.marks` is the one order every renderer and hit test reads. Empty means the order by kind as before:
  markers, pens, arrows, then notes, each kind in the order it was added. So every render of an edit with no order
  keeps its bytes (`MarkOrderTests` renders both ways and compares them; `GoldenRenderTests` hold the rest).
- Otherwise the marks the order lists come first, in its order, and a mark added since lies over them, in the order by
  kind. A deleted mark's id is skipped, so a delete, the eraser and undo need no bookkeeping. Bring to front and Send
  to back write the whole order out again with live ids only (`ShotImage.bringToFront`, `sendToBack`). A duplicated
  screenshot keeps its marks' ids and so their order.
- The order is per screenshot, as marks are. Every mark of a later screenshot is still drawn over an earlier one's.
- Redactions are not in it: they burn into the screenshot's pixels, under every mark.
- An undo snapshot holds one more array of ids per screenshot.
- Touches follow the same order. With no tool open one layer, `MarkTouchOverlay`, takes the touches on every line,
  arrow and note, each touch area stacked bottom to top as they are drawn. A touch lands on the mark drawn on top
  where the finger is, whatever its kind (`EditorModel.markTouched`): a tap picks it (`tapMark`), a drag moves it
  (`beginMarkMove`, `moveMark`, `finishMarkMove`) and a still press opens the hold menu on it. So once an arrow is
  brought to the front over a note, a drag on the overlap moves the arrow. A line or an arrow is touched from 14
  points away and a note from 10 (`EditorModel.lineReach`, `noteReach`), as their touch areas (`MarkTouchShape`).
  The picked mark's handles and the note being typed in lie over the layer, so they keep their touches. In Draw a tap
  picks the line or arrow drawn on top (`tapInDraw`), and Arrow and Text stack their own marks in the same order.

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

## Lifted marks

A drag on a picked line, arrow, note or box used to edit a draft that rendered the whole preview on every touch move.
The outline followed the finger at once and the content followed one render later, so it trailed. Now the drag lifts
the mark (`EditorModel.Lift`):

- When the drag starts, the preview renders once without the mark (`renderRequest` leaves it out). A move changes
  only the mark, so the preview's input stays the same and nothing renders until the drag ends.
- A line, an arrow or a note is drawn alone into a small transparent bitmap at the preview's scale (`MarkLayer`,
  through the screenshot's `Placement` and `MarkRenderer.draw`, as `Renderer.render` draws it). `LiftedMarkView`
  shows it over the preview and moves it with the outline: a shift for a move, plus a turn and a size about the
  center for a note's handle. The layer is drawn again only when the mark changes by more than a move (a resize, a
  turn, a bend, a new arrow's end), and that is the one mark, never the whole picture. A marker's layer multiplies.
- A box burns its pixels in, so it has no layer. While it moves the canvas shows a live stand-in on the box's frame:
  the preview under it, blurred or pixelated, or its fill for redact and erase, with the tint's wash. This differs
  from the first plan, which kept rendering during the drag (latest wins, at a smaller size). Every one of those
  renders burned the whole screenshot again, and its result showed the box where it was a render ago, so the burned
  box still trailed the outline. The cost is that a moving box shows an approximation, over its whole area even when
  it hides only words, and not the burned look. The real render replaces it when the drag ends. A text box stays
  lifted until Vision has found the words in its new area, so the move never shows them unhidden.
- When the drag ends it is one undo step, as before. The lift lands and the preview renders once with the mark. The
  canvas shows the layer only while the preview on screen was rendered without the mark (`previewLiftToken`), and the
  lift is let go in the turn the preview with the mark shows, so the start never shows the mark twice and the end
  never flickers. Each lift has a token, so a late render never shows or lets go of a newer one.
- Typing in a note lifts it the same way, for the whole typing (`EditorModel.editText`). A text view with clear
  letters sits on the note and takes the keys (`NoteTextEditor`, docs/design/text.md "Typing"); the note's layer under
  it draws the words, so a letter draws the note alone and never the whole picture. The corner handle keeps that lift
  while the note is typed in, and the typing's end lands it.
- A lifted line, arrow or note keeps its place in the order. The preview also leaves out the marks of its screenshot
  drawn over it (`ShotImage.marks(over:)`), and the canvas shows each of them on its own layer over the lifted one
  (`EditorModel.liftCover`), drawn once when the lift starts. A marker's layer multiplies, as the render does. With
  nothing over the lifted mark there are no extra layers. Marks of a later screenshot stay in the preview, under the
  lifted layer, until it lands.
- Preview only: `Renderer.render` and every export are unchanged, so `GoldenRenderTests` keep their bytes.
- `LiveDragPerfTests` moves a note, an arrow, a line and a box 30 steps through the model and holds each drag to one
  render to lift, none per move and one to land, and a move to one layer. It types 30 letters in a note the same way,
  with no render per letter. It prints `perf live_drag_<kind>_...`.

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
- `MarkOrderTests`: the order by default, after a reorder, after a delete and in a duplicate; an old saved edit opens
  with no order; no order renders byte for byte as the order by kind; an arrow brought to the front is drawn over a
  note, with and without a backdrop; the hold menu's items and one undo step; a lifted mark stays under the marks over
  it; a tap and a drag on an overlap reach the mark drawn on top, and in Draw a tap picks the line or arrow on top.
- UI: `OneThumbTests.testAHoldOnAMarkBringsItToTheFrontOrSendsItBack`, capture "OneThumb-hold-mark-order", and
  `OneThumbTests.testADragOnTheOverlapMovesTheMarkBroughtToTheFront`, capture "OneThumb-drag-front-mark".
