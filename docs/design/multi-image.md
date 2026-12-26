# Several images in one edit

Goal (owner, 2026-12-07): "adding more than one images to edit, with supported backdrop and everything else ... nice toolbar and design to make it well customization". One edit can hold 2 to 6 screenshots, laid out on one backdrop, each still taking crop, turn, hide, arrows and text, then copied as one picture.

## Data shape (Models.swift first, after the Text tool has landed)
- `ShotImage` (per image): id, source: SourceImage, crop, quarters, redactions, arrows, texts. Everything that today lives on ShotDocument except the backdrop.
- `ShotDocument`: images: [ShotImage] (never empty, at most 6), backdrop: Backdrop?, arrangement: Arrangement, activeImageID.
- `Arrangement`: style (row, column, grid, cascade), gap 0...1 (share of the median image short side), align (start, center, end), and match sizes (every image scaled to a shared height in a row, a shared width in a column). Choosing an alignment turns match sizes off, so a shorter screenshot moves, and on a backdrop the group moves that way too (`EditorModel.setAlignment`).
- `Selection` (from the Text work) also carries the image id, so a picked box, arrow or note belongs to one image.
- Saved state: `DocumentState` gets images: [ImageState]. A document.json without "images" decodes as one image (today's fields). RecentStore keeps source.png for the first image and source-<id>.png for the rest.
- No field that must stay nil. Every caller migrates in one wave.

## Render (one pipeline)
- `Renderer.render` stays the only entry. One image: today's path, byte-identical. Several: each image burns (turn, crop, hide) at the size it is drawn, and its arrows, text and lines are drawn over every card afterwards (`canvas-marks.md`), `Layout.composition` places the cards, `BackdropRenderer` draws the backdrop and N cards (shadow, radius, inset per card). No backdrop: transparent canvas with the gaps.
- Cascade: cards overlap by about a third with a small alternating tilt; later images on top; the active one does not jump to the top.
- Memory: the decode budget is shared across images (budget / count, floor so text stays legible), unit-tested. The output budget stays 48 MP in the app. The share extension stays one image in v1 (killed near 120 MB) but builds with the new model.

## Editor
- Active image: a tap on an image makes it active (coral ring, 2+ images only) and opens the screenshots: their list, another one, and the layout. A word under that tap is not hidden unless Hide is open. Crop, Hide, Arrow, Text and the wand act on it. Every gesture maps through the rect of the image under the finger or the active one. While Crop is open the active image shows alone.
- A drag on the backdrop moves the whole group. With Backdrop open, a drag that starts on one screenshot moves that one alone (see "Moving one screenshot").
- Image strip: with 2+ images, a row of small thumbnails above the tool bar (rounded squares, not the Recent stack's fanned cards), the active one ringed, "+" at the end, a hold to reorder by drag, a context menu with Replace, Duplicate, Delete. The layout button sits at the strip's start and opens the layout controls inline: four arrangement icons, gap slider, align, match sizes. With 1 image: a "+" (photo.badge.plus) in the top bar next to the Recent stack.
- Backdrop panel also shows the layout row when 2+ images, so a backdrop and its layout tune together.
- Adding images: PhotosPicker up to 6 (ordered). Auto-hide runs once per added image, one undo step each. Home's Photos, Paste and Files open one image, so the core loop stays within 5 taps; more come from the editor's +.
- A hold opens the menu at the finger (`docs/design/one-thumb.md`, 4.1), and its Copy words reads the image under the finger.
- No new tool on the bar (it is full at five tools).

## Moving one screenshot (TestFlight feedback #42)

"More than one images - we can freely move position of them."

- Where: the Backdrop tool, which already slides the group (`BackdropMoveOverlay`). A drag that starts on a screenshot moves that one; a drag that starts on the backdrop moves them all. Everywhere else a drag on the picture draws a box, a line or an arrow, so a move there would clash. A hold-then-drag was the other choice: it would work with no tool open, but the hold now opens the menu, and a second meaning for a still finger is hard to find and easy to trigger by mistake.
- Storage: `ShotImage.offset` (`ImageOffset`), `Models.swift` first. It is a share of the canvas (1 is the whole width or height), so it keeps its meaning when the padding, the aspect or a screenshot's size changes. Older edits have none and decode with zero.
- Layout: `Layout.composition` arranges and places the group as before, then moves each card by its offset in whole pixels (`Layout.shift`). The canvas never changes size and the other screenshots keep their places. The card as drawn is held on the canvas. A zero offset is skipped, and one screenshot ignores its offset, so both render as before (`GoldenRenderTests`, `ImageOffsetTests`).
- The drag stores the offset the canvas allowed (`Layout.heldOffset`), so the next drag starts where the screenshot is, and a move that ends within 1.5% of the canvas of the screenshot's own place, along an axis, snaps onto it with a tick.
- One drag is one undo step. Reset positions in the layout controls puts every screenshot back, as one step.
- A new arrangement keeps the moves: they are "from where the arrangement puts it", and Reset positions is next to the arrangements. The last screenshot left after a delete drops its move, a duplicate keeps it, and a replacement takes the place of the old picture.
- Marks need nothing: the preview and the export place them through the same `Placement`.
- VoiceOver: with Backdrop open each screenshot is an element with Move left, right, up and down.

## Resizing and turning one screenshot (TestFlight feedback #52)

"Should be able to resize or move if have more than one image. Add a guide or handles to resize, rotate or move it."

- Storage: `ShotImage.scale` (1 is the size the arrangement gives it) and `ShotImage.rotation` (clockwise radians, over
  the arrangement's tilt), beside `offset` in `Models.swift`. Older edits have neither and decode as 1 and 0.
- Layout: `Layout.composition` arranges and sizes the canvas as before, then turns each card by its rotation and scales
  it about its center (`Layout.adjusted`), then moves it by its offset. The result is the card's `Placement`, so the
  renderer, the marks (`Renderer.canvasPoint`, `MarkLayer`), the hidden areas (burned into the card), the hit tests
  (`Placement.contains`, `imagePoint`) and the overlays (`imageFrame` and the one `rotationEffect` in
  `drawingOverlays`) all follow with no case of their own. A screenshot at scale 1 and no turn is skipped, so an edit
  nobody resized renders as it did (`ImageTransformTests`, `GoldenRenderTests`).
- The canvas keeps its size. A scale is held between a quarter (`Layout.minImageScale`) and the size at which the
  card, as turned, still fits on the canvas (`Layout.held(_:fitting:on:)`), and a card that would run past an edge is
  slid back onto it, so the canvas never cuts a card. In a tight canvas (no backdrop) a turned card gets smaller until
  it is upright again; it keeps its stored scale for that. The resize stores the held scale (`Layout.heldScale`), so
  the next one starts where the card is, and it snaps onto 1 within 3%.
- Turning is free. Within 4 degrees of a quarter turn it snaps onto it with a light tap (`Layout.snappedRotation`).
- Handles (`ImageHandlesOverlay`, `ImageHandleGeometry`): with two or more screenshots, no tool open or Backdrop open,
  nothing picked and the picture not zoomed in, the active screenshot shows a size dot on each corner, a turn knob on a
  stem off the middle of its top edge, and a move grip on the middle of its bottom edge. Each turns with the card. A
  drag on a dot resizes it about its center, a drag on the knob turns it around its center, a drag on the grip moves
  it. Each drag is one undo step. Only the handles take touches.
- Why a grip and not the card: with no tool open a drag on the picture hides an area, and that stays (see "Moving one
  screenshot"). In Backdrop a drag on the card already moves it, so there the grip is left out.
- A touch on a handle that lies over another screenshot keeps the active one (`EditorCanvas.activateImage`).
- The handles stay where a finger reaches them. With the dock up the picture moves up until the dots and the grip
  are clear of it, as it does for a picked box (`EditorCanvas.dockLift`). The knob sits on its stem above the card
  while its whole touch area shows, below the output size, inside the canvas and above the dock; otherwise, as on a
  card flush with the top of a picture with no backdrop, its stem points into the card (`ImageHandleGeometry.knobInside`).
  The lift and the knob's side hold still from touch down to the end of a drag (`EditorCanvas.HandleFit`), so a
  handle never slides out from under the finger.
- Reset: the strip's menu and the hold menu (`hold.resetImage`) put one screenshot back at its arranged place, size
  and angle (`EditorModel.resetImage`), shown only when it was moved, resized or turned. Reset positions in the layout
  controls puts every screenshot back. Each is one undo step.
- A replacement takes the old picture's place, size and turn; the last screenshot left after a delete drops them.
- VoiceOver: the dots are "Size" (swipe up or down for 10% more or less), the knob is "Turn" (15 degrees a swipe), and
  the grip is "Move" with Move left, right, up and down.

## Current rules

Where an older section above disagrees, this section wins.

- With two or more screenshots, `ImageStrip` is the second row of the tray at rest (not a row above the tool bar), and the editor's + adds more (Home opens one). Its thumbnails are rounded and in order, with the active one ringed in coral. A tap makes one active, a drag reorders, and a hold gives Replace, Duplicate and Delete.
- The active screenshot (`activeImageID`) is picked in `ImageStrip` or by a touch on it. Picking is no undo step.
- An old `document.json` with top-level fields still opens (`DocumentState`).
- Duplicate copies the edit's files (`RecentStore.duplicate`). A screenshot not edited since it was opened at a smaller size keeps its stored geometry and `sourceSizes`, so reopening it in the app and the extension never rescales it again.
- The layout button at the start of `ImageStrip` opens `LayoutControls` (row, column, grid, cascade, gap, align, Same size) in a card above the dock. Backdrop's More shows the same controls. The active screenshot has a coral ring on the canvas, and a touch on another makes it active.
- With Backdrop open, a drag that starts on one screenshot of several moves that one alone, and a drag that starts on the backdrop slides them all (`BackdropMoveOverlay`). It lives in Backdrop because a drag on the picture draws a box, a line or an arrow everywhere else. Reset positions puts every screenshot back (`EditorModel.resetImagePositions`).
- `ShotImage.offset`, `scale` and `rotation` are applied after the arrangement: turn and scale about the card's
  center, then the move. With every offset at zero, scale at 1 and rotation at 0 the layout is what it was, and one
  screenshot ignores all three. With a backdrop, a move then reframes the canvas so the padding around the cards
  stays equal on every side (issue #57). The canvas grows instead of pinning a card to the old edge.
- With two or more screenshots and no tool open (or Backdrop open), the active one shows handles to resize, turn and
  move it (see "Resizing and turning one screenshot"). Reset in the strip's menu or the hold menu puts it back.

## v1 limits (told to the owner)
- Arrows and text belong to one image, so an arrow cannot point from screen 1 to screen 2.
- The share extension edits one image, and its Recent stack hides edits of several so it never decodes them.

## Units, each green on CI
1. Golden renders on main for fixture documents (backdrop, crop, turn, boxes, arrows, text); then split the model and migrate saves; goldens byte-identical; old document.json loads.
2. Layout.composition and N-image render with unit tests (each arrangement, gap, align, transparent no-backdrop, budget split).
3. Active image and gesture mapping.
4. Add, delete, reorder, replace; the strip.
5. Layout controls (strip and Backdrop panel).
6. Home multi-select.
7. UI tests and captures (iPhone, landscape, iPad, dark), docs/design/multi-image.md, AGENTS.md, site section.
