# Arrows

> Update 2026-12-09: Arrow is its own tool on the bar again, and the wand left the bar for Find private in the Hide panel. See `docs/design/editor-redesign.md`.

An arrow points at one thing in a screenshot. It is drawn over the redacted picture and exported with it.

## Where it lives

- Arrow is a mode of Draw, the second tool on the bar, after Backdrop (`docs/design/draw.md`). The bar has five
  tools (Backdrop, Draw, Text, Hide, Crop), the wand and Copy in one 56 point card, and a sixth tool does not fit a
  375 point phone, so Draw holds Pen, Marker, Arrow and Eraser. A hold on a word still copies text.
- It sits next to Hide because both mark the image by a drag. It is not a mode inside Hide: hiding is about privacy,
  and arrows would be lost on people who never open that panel.
- With no panel open a drag still draws a hide box, the fastest path of the core loop.
- The loop with an arrow is open, Draw, Arrow, drag, Done, Copy: six taps. Draw remembers its mode, so the next
  arrow is open, Draw, drag, Done, Copy: five.

## Gestures

- Draw open in Arrow mode: one finger drags from the tail to the head. The arrow is drawn live by the renderer, so what the
  finger draws is what Copy exports. A drag shorter than 16 image pixels leaves nothing.
- A tap on an arrow picks it, in Draw or with no panel open. In Pen or Marker the tap switches Draw to Arrow, so
  the arrow's handles and controls show. A drag on an arrow moves it. The eraser takes away an arrow it touches.
- The picked arrow shows three round handles (white with a coral ring, like a box's corners): start, middle, end.
  The ends aim it. The middle bends it: the curve is a quadratic that passes through the handle, so the handle
  always sits on the arrow. Moving an end carries the bend with it, and a straight arrow stays straight.
- Points stay on the canvas, so no handle goes out of reach. An arrow can start, end or bend over the backdrop
  (`docs/design/canvas-marks.md`). Two fingers pan and pinch, as with boxes.
- One drag is one undo step. So is a style, a color, a width drag and Delete.

## Controls

- `ArrowBar` floats next to the picked arrow when no panel is open. The canvas places it with the same code as
  `RedactionBar` (above, else below, kept on screen) and it has the same grab handle.
- Row one: the four styles as small drawings, the current one filled ink, then Delete. Row two: five color dots
  (coral, yellow, blue, black, white). A hold on a dot opens `RedactPalette`. Row three: a width slider with a thin
  and a thick mark at its ends.
- Draw's panel in Arrow mode is a single-detent sheet on `Theme.page` with the row of nibs, then the same controls (`ArrowStyleOptions`), an
  "Add an arrow" button for people who do not drag, Delete for the picked arrow and an ink Done.
- Picking an arrow lets go of a box and picking a box lets go of an arrow, so one bar shows at a time.

## Styles

- Bold (default): a shaft that grows from a thin tail into a filled triangular head. Reads at any size.
- Outline: the bold shape with a light fill and a colored edge, for busy pictures.
- Line: an even stroke with an open V head and round caps. Two heads: the line with a V at both ends.
- The head follows the width (about 3.4 widths long), and an arrow too short for its width gets thinner. The width
  is 0...1 and maps to 0.8% to 4.5% of the picture's short side, so arrows scale with the image.
- Under the color goes a thin edge (white, or ink under a light color) and a soft shadow, for light and dark shots.

## Data and render

- `Arrow` in `Models.swift`: id, start, control (the point the curve passes through) and end in image pixels in the
  turned frame, a style, a width and a `RedactTint`. `ShotDocument.arrows` defaults to empty for older Recents.
- `ArrowGeometry` builds the path and `ArrowRenderer` draws it. `Renderer.render` draws arrows over every card,
  placed through their screenshot's place on the canvas and not cut by the crop (`docs/design/canvas-marks.md`). A
  turn rotates the points and a smaller decode scales them.

- The last style, color and width are kept in `SharedContainer.defaults` (`SettingKey.arrowStyle`, `arrowTint`,
  `arrowWidth`). Reset editor choices clears them.

## Accessibility

- Every control is a 44 point target with a label. Style buttons read their name and the selected trait.
- Each arrow is one VoiceOver element ("Arrow 1 of 2", its style and color). Its actions move it, a swipe up or down
  bends it, and Delete removes it. "Add an arrow" places one with no drag.
- The slider's end marks are shapes, not words, so Dynamic Type cannot clip them. The panel scrolls at large sizes.
