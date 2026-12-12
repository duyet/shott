# Several screenshots

One to six screenshots in one edit on one backdrop. A strip in the tray picks the active one, the layout controls turn the
row into a column, grid or cascade, and in Backdrop a drag on one screenshot moves that one alone.

## Sub-features

- `multi.strip`: `editor.strip` with `strip.image.<n>` (selected = active), `strip.add` (+), `strip.layout`.
- `multi.layout`: `layout.style.row|column|grid|cascade`, `layout.gap` (a slider); the same controls sit behind Backdrop's `backdrop.advanced`.
- `multi.move`: with Backdrop open, `backdrop.move.<n>` (value "In its place" or "Moved"); a drag on one moves it; one drag is one undo step.
- `multi.reset`: `layout.resetPositions`, enabled only while a screenshot is moved.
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
- One screenshot: with `-fixture`, `editor.strip` does not exist and `tool.add` shows at the dock's edge; a tap on its near half (`coordinate(withNormalizedOffset: (0.2, 0.5))`) opens the photo picker.
- Class: `MultiImageFlowTests` (`testSeveralScreenshotsOnOneBackdrop`, `testOneScreenshotOffersAddOnTheDock`).
  Run: `verify.sh launch <branch> ShottUITests/MultiImageFlowTests`.
  Captures: "Multi-backdrop", "Multi-row", "Multi-strip", "Multi-grid", "Multi-moved", each with " dark" in dark.
  On an iPad the same flow is `IPadTests/testSeveralScreenshots`; on its side it is `LandscapeTests/testSeveralScreenshotsOnItsSide`.

## Gotchas

- The scan on open takes up to 60 s on a loaded runner: wait on `redact.auto` being enabled before asserting the strip, or the strip can be re-laid mid-assert.
- `backdrop.move.<n>` elements do not take hits (`allowsHitTesting(false)`); the drag goes through their coordinate onto the canvas overlay. Use the second screenshot: it sits in the top row of the grid, clear of the dock.
- `strip.add` opens a photo picker; the test never taps it. Adding more screenshots from Photos is not driven on CI.
- The strip is the tray's second row at rest, so it disappears while a tool is open and returns when the tool is put away.
