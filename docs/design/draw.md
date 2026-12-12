# Free drawing (Markup)

> Update 2026-12-09: Arrow is its own tool on the bar again, and the wand left the bar for Find private in the Hide panel. See `docs/design/editor-redesign.md`.

Goal (owner, 2026-12-07): "add feature for free drawing like iOS screenshot, next to adding text".

## Now

Where an older section below disagrees, this section wins.

- Arrow is its own tool again (`docs/design/arrows.md`), not a mode of Draw. Draw is one tool with three modes in a row of nibs (`DrawModeRow`): Pen, Marker and Eraser.
- A stroke (`Stroke` in `Models.swift`) has a kind, points in image pixels in the turned frame (simplified once on lift, `StrokeGeometry.simplified`), a width (0...1, a share of the picture's short side per kind) and a `RedactTint`. Points may fall outside the picture, on the backdrop. One drag is one undo step.
- With Draw open in Pen or Marker one finger draws, on the screenshot or the backdrop (`StrokeOverlay` shows the line live and adds it on lift), two fingers pan and pinch, a tap picks a line, a tap on an arrow opens the Arrow tool on it, and a tap on bare image with nothing picked leaves a dot. Eraser takes away every line and arrow a drag touches.
- With no tool open a tap picks a line and a drag moves it. The tray shows its color dots and Delete, with the width slider behind More. Draw shows the same controls (`StrokeStyleOptions`). The mode and each kind's color and width are remembered.

## Where it lives
- The bar cannot take a sixth tool on a phone (measured: 5 tools + wand + icon-only Copy just fit 331 pt). So Arrow becomes Draw: one tool (symbol "pencil.tip.crop.circle" or "scribble.variable"), title "Draw", pastel .blush (Arrow's). Its palette, like the iOS Markup tool row: Pen, Marker, Arrow, Eraser. Arrow keeps every behavior it has today as a mode of Draw. Bar: Backdrop, Draw, Text, Hide, Crop, wand, Copy.
- The palette is a row of nib drawings in our pastel style (not PKToolPicker, which is system UI), the current one raised and filled ink, then color dots and a width slider (shared controls: RedactTintSwatches, RedactColorGrid, the width slider shape).

## Data shape (Models.swift)
- enum StrokeKind: String, Codable, CaseIterable { case pen, marker }
- struct Stroke: Identifiable, Codable, Hashable, Sendable { id, kind, points: [PixelPoint] (turned frame, simplified with Ramer-Douglas-Peucker at about 0.75 px), width 0...1 (share of the short side, pen 0.3% to 3%, marker 1.5% to 8%), tint: RedactTint }
- DocumentState.strokes, decodeIfPresent ?? []. Selection gains .stroke(UUID).
- Not PencilKit: PKDrawing adapts ink to dark mode, renders through UIKit, and its tool picker is system UI; a stroke list keeps one render pipeline in ShottKit, testable, and the same in preview and Copy.

## Render
- StrokeGeometry: Catmull-Rom smoothing to a CGPath (pure, shared by renderer, live preview and hit test).
- StrokeRenderer: pen = opaque round-capped stroke with the arrows' thin contrast edge off (pens look like ink); marker = flat caps, 40% alpha, multiply blend, so text under it stays readable. Order: turn, crop, redactions, backdrop and cards, then marker strokes, pen strokes, arrows, text over every card, unless a mark was reordered (`docs/design/canvas-marks.md`, "Order"). A turn rotates points; crop shifts them but no longer cuts them (`docs/design/canvas-marks.md`); a smaller decode scales them.
- While the finger moves, the canvas draws the stroke in progress with StrokeGeometry as a SwiftUI Path over the image (same geometry), and commits it to the document on lift (one undo step). No full render per touch.

## Gestures
- Draw open, Pen or Marker: one finger draws, two fingers pan and pinch. A dot (tap) draws a dot. A tap waits out the double-tap window, so a double tap only zooms and leaves no dot.
- Eraser: object eraser like iOS: a drag deletes every stroke it touches (one undo step per drag).
- With no panel open: a tap on a stroke picks it (dashed bounds, StrokeBar with colors, width, Delete); a drag moves it. Arrows pick as today.
- In Draw with Pen or Marker one surface takes every one-finger touch, so a drag across other lines draws over them. A tap on a line picks it and switches Draw to its kind; a tap on an arrow picks it and switches to Arrow. Where a line and an arrow cross, the one drawn on top is picked (`ShotImage.marks`). A tap on bare image lets go of the pick, and with nothing picked leaves a dot. Only the picked line takes a drag to move it.
- The eraser also takes away arrows it touches, since Arrow is a mode of Draw.
- Hold to copy text still works with no panel open.

## Remembered
- Last kind, color and width per kind in SharedContainer.defaults; Reset editor choices clears them. isInUse(.draw) = arrows or strokes.

## Tests
- Unit: stroke pixels inside bounds only, marker leaves text readable (alpha), simplification bounds point count, turn/crop/scale transforms, old saves decode, eraser removes touched strokes only.
- UI: DrawFlowTests: open Draw, draw a pen squiggle, switch to Marker, highlight, erase one, captures "Draw-pen", "Draw-marker", "Draw-palette", dark, landscape, iPad. ArrowFlowTests move under Draw's Arrow mode.
- SITE crop "draw" (+ GIF) in scripts/appstore_screens.py; docs/design/draw.md; arrows.md and AGENTS.md updated for the Draw tool.
