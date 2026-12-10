# Several images in one edit

Goal (owner, 2026-12-07): "adding more than one images to edit, with supported backdrop and everything else ... nice toolbar and design to make it well customization". One edit can hold 2 to 6 screenshots, laid out on one backdrop, each still taking crop, turn, hide, arrows and text, then copied as one picture.

## Data shape (Models.swift first, after the Text tool has landed)
- `ShotImage` (per image): id, source: SourceImage, crop, quarters, redactions, arrows, texts. Everything that today lives on ShotDocument except the backdrop.
- `ShotDocument`: images: [ShotImage] (never empty, at most 6), backdrop: Backdrop?, arrangement: Arrangement, activeImageID.
- `Arrangement`: style (row, column, grid, cascade), gap 0...1 (share of the median image short side), align (start, center, end), and match sizes (every image scaled to a shared height in a row, a shared width in a column).
- `Selection` (from the Text work) also carries the image id, so a picked box, arrow or note belongs to one image.
- Saved state: `DocumentState` gets images: [ImageState]. A document.json without "images" decodes as one image (today's fields). RecentStore keeps source.png for the first image and source-<id>.png for the rest.
- No field that must stay nil. Every caller migrates in one wave.

## Render (one pipeline)
- `Renderer.render` stays the only entry. One image: today's path, byte-identical. Several: each image burns (turn, crop, hide) at the size it is drawn, and its arrows, text and lines are drawn over every card afterwards (`canvas-marks.md`), `Layout.composition` places the cards, `BackdropRenderer` draws the backdrop and N cards (shadow, radius, inset per card). No backdrop: transparent canvas with the gaps.
- Cascade: cards overlap by about a third with a small alternating tilt; later images on top; the active one does not jump to the top.
- Memory: the decode budget is shared across images (budget / count, floor so text stays legible), unit-tested. The output budget stays 48 MP in the app. The share extension stays one image in v1 (killed near 120 MB) but builds with the new model.

## Editor
- Active image: a tap on an image makes it active (coral ring, 2+ images only). Crop, Hide, Arrow, Text and the wand act on it. Every gesture maps through the rect of the image under the finger or the active one. While Crop is open the active image shows alone.
- A drag on the backdrop moves the whole group (per-image positions later).
- Image strip: with 2+ images, a row of small thumbnails above the tool bar (rounded squares, not the Recent stack's fanned cards), the active one ringed, "+" at the end, a hold to reorder by drag, a context menu with Replace, Duplicate, Delete. The layout button sits at the strip's start and opens the layout controls inline: four arrangement icons, gap slider, align, match sizes. With 1 image: a "+" (photo.badge.plus) in the top bar next to the Recent stack.
- Backdrop panel also shows the layout row when 2+ images, so a backdrop and its layout tune together.
- Adding images: PhotosPicker up to 6 (ordered). Auto-hide runs once per added image, one undo step each. Home's Photos, Paste and Files open one image, so the core loop stays within 5 taps; more come from the editor's +.
- A hold opens the menu at the finger (`docs/design/one-thumb.md`, 4.1), and its Copy words reads the image under the finger.
- No new tool on the bar (it is full at five tools).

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
