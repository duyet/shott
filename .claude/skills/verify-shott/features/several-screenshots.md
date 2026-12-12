# Several screenshots

One to six screenshots in one edit on one backdrop. A strip in the tray picks the active one, the layout controls turn the
row into a column, grid or cascade, and in Backdrop a drag on one screenshot moves that one alone. The active screenshot
shows handles to resize, turn and move it.

## Sub-features

- `multi.strip`: `editor.strip` with `strip.image.<n>` (selected = active), `strip.add` (+), `strip.layout`.
- `multi.layout`: `layout.style.row|column|grid|cascade`, `layout.gap` (a slider); the same controls sit behind Backdrop's `backdrop.advanced`.
- `multi.move`: with Backdrop open, `backdrop.move.<n>` (value "In its place" or "Moved"); a drag on one moves it; one drag is one undo step.
- `multi.reset`: `layout.resetPositions`, enabled only while a screenshot is moved, resized or turned.
- `multi.transform`: with no tool open (or Backdrop open) and nothing picked, the active screenshot shows
  `image.resize.topLeading|topTrailing|bottomTrailing|bottomLeading` (value "N percent"), `image.rotate` (value
  "N degrees") and, with no tool open, `image.move` (value "In its place" or "Moved"). A drag on a dot resizes, a drag
  on the knob turns, each one undo step. The strip's hold menu and the canvas hold menu (`hold.resetImage`) offer Reset
  on a screenshot that was moved, resized or turned.
- `multi.add`: `tool.add` (Add screenshots), the dock's seventh tool; a single screenshot has no strip.
- `multi.copy`: Copy keeps the edit in Recent.

## How to get to it (user POV)

- Pick several photos at once on Home (Photos), or open one and tap Add on the dock.

## Driving it with XCUITest on CI

Preconditions: `["-fixtureSeveral", "-uitest", "-appearance", "light"|"dark"]` opens three screenshots as one edit
(`SampleScreenshot.severalArgument`); `["-fixture", "-uitest"]` for the single-screenshot case. iPhone simulator (the class skips on an iPad).
- Open: `strip.image.0` exists and is selected, `strip.image.2` exists, `strip.image.3` does not, `strip.add` exists.
- Wait for the scan: open Hide, wait until `redact.auto` is enabled (every screenshot is read on open), close it.
- Backdrop: `app.openTool("backdrop")`, tap `gradient.2`, `app.expandOptions("backdrop.advanced")`. Result: `layout.style.grid` exists.
- Active: tap `strip.image.1`. Result: it is selected, `strip.image.0` is not.
- Layout: tap `strip.layout`. Result: `layout.style.row` is selected, `layout.gap` exists. Tap `layout.style.grid`: selected, `editor.undo` enabled. Tap `strip.layout` again to close.
- Move: open Backdrop, find `backdrop.move.1` (value "In its place"), press and drag it by about (-0.4 width, +0.3 height). Result: value "Moved".
- Reset: `strip.layout`, tap `layout.resetPositions`. Result: it becomes disabled.
- Copy: `export.copy`. Result: `recent.0` exists.
- Resize and turn (`testResizeAndTurnTheActiveScreenshot`): on `gradient.2` in a grid, tap `strip.image.1`. Drag
  `image.resize.topTrailing` by (-30, +30) points: its value leaves "100 percent". Drag `image.rotate` by (+60, +20):
  its value leaves "0 degrees". `editor.undo` takes back the turn alone. A 1.2 s hold on the card's middle (between
  `image.resize.topLeading` and `image.resize.bottomTrailing`) shows `hold.resetImage`; a tap puts the size back to
  "100 percent". The strip's context menu has the same Reset; it is not driven on CI.
- One screenshot: with `-fixture`, `editor.strip` does not exist and `tool.add` shows at the dock's edge; a tap on its near half (`coordinate(withNormalizedOffset: (0.2, 0.5))`) opens the photo picker.
- Class: `MultiImageFlowTests` (`testSeveralScreenshotsOnOneBackdrop`, `testResizeAndTurnTheActiveScreenshot`,
  `testOneScreenshotOffersAddOnTheDock`).
  Run: `verify.sh launch <branch> ShottUITests/MultiImageFlowTests`.
  Captures: "Multi-backdrop", "Multi-row", "Multi-strip", "Multi-grid", "Multi-moved", each with " dark" in dark, and
  "Multi-image resized", "Multi-image rotated".
  On an iPad the same flow is `IPadTests/testSeveralScreenshots`; on its side it is `LandscapeTests/testSeveralScreenshotsOnItsSide`.

## Gotchas

- The scan on open takes up to 60 s on a loaded runner: wait on `redact.auto` being enabled before asserting the strip, or the strip can be re-laid mid-assert.
- `backdrop.move.<n>` elements do not take hits (`allowsHitTesting(false)`); the drag goes through their coordinate onto the canvas overlay. Use the second screenshot: it sits in the top row of the grid, clear of the dock.
- `strip.add` opens a photo picker; the test never taps it. Adding more screenshots from Photos is not driven on CI.
- The strip is the tray's second row at rest, so it disappears while a tool is open and returns when the tool is put away.
