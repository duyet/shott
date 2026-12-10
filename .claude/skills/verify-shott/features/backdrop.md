# Backdrop

Puts the screenshot on a card over a gradient, a wallpaper or a photo of the user's, with padding, corners and a
shadow. A tool the edit uses shows a dot under it in the dock.

## Sub-features

- `backdrop.gradient`: pick a gradient swatch.
- `backdrop.wallpaper`: pick a bundled wallpaper.
- `backdrop.photo`: Your photo (PhotosPicker), remembered photos, blur.
- `backdrop.shape`: padding (size) and corner/inset sliders.
- `backdrop.inuse`: `tool.backdrop` reads "In use" once a backdrop is set.

## How to get to it (user POV)

- The Backdrop tool, first in the dock.
- (Redesign branch) a tap on the backdrop around the picture opens it.

## Driving it with XCUITest on CI

Preconditions: `["-fixture", "-uitest"]`.
- Open: `app.openTool("backdrop")`. Result: the tray shows swatches.
- Pick: tap `gradient.0` (or `wallpaper.meadow` via the swatch helper, which scrolls the row). Result: the picture
  sits on a card; capture it; `tool.backdrop` value is "In use".
- Undo: tap `editor.undo`. Result: the bare picture again.
- Classes: `VisualTourTests` (wallpaper), `BackdropPhotoTests` (your photo), `IPadTests/testStoreBackdrop`.

## Gotchas

- Wallpaper swatches sit far along a sideways row: use the helper that scrolls until the id is hittable.
- The share extension reads wallpapers from the app's bundle; a missing one draws the first gradient, so a capture
  that shows a gradient where a wallpaper was picked is a failure, not a pass.
