# Crop and turn

Trims the picture to a shape and turns it in quarter steps. Crop is a mode: the top bar shows Cancel and Done instead of
Back and Copy, Done keeps the crop and Cancel puts the crop and the turn back as they were when Crop opened.

## Sub-features

- `crop.area`: drag the corners of the `Crop area` element (an accessibility element labelled "Crop area", value "W by H pixels") on the canvas.
- `crop.aspect`: `crop.aspect.free|original|square|portrait4x5|portrait3x4|story9x16|wide16x9` in the tray.
- `crop.rotate`: `crop.rotate` turns the picture a quarter clockwise; four turns end where they began.
- `crop.reset`: `crop.reset`, disabled while the crop is whole and free.
- `crop.done`: `mode.done` keeps it; `mode.cancel` (`EditorModel.cancelCrop`) puts the crop and the turn back.
- `crop.inuse`: `tool.crop` value "In use" when the edit is cropped or turned.
- `crop.size`: `editor.size` (a static text) reads the output size.

## How to get to it (user POV)

- The Crop tool in the dock, or "Crop" in the hold menu (`hold.crop`).

## Driving it with XCUITest on CI

Preconditions: `["-fixture", "-uitest", "-appearance", "light"|"dark"]`; the iPhone simulator.
- Open: `app.openTool("crop")`. Result: `crop.rotate` and `mode.done` exist, `export.copy` does not (Done takes its place).
- Turn: tap `crop.rotate`; read `editor.size`'s label before and after. Four taps return the first size.
- Cancel: with the turn made, tap `mode.cancel`. Result: `tool.crop` no longer reads selected (`waitUntilNotSelected`) and `editor.size` is the label from before.
- Done: open Crop again, tap `mode.done`. Result: `tool.crop` is not selected, `tool.redact` is hittable, `export.copy` is back.
- Accessibility: the `Crop area` element exists and its value ends with "pixels".
- Classes: no class is only about Crop. The proven pieces are in `OneThumbTests` (`testEachToolsTrayOnTheDock`: Cancel and Done),
  `EditorFlowTests` (`testBackdropThenCopyPutsAPaddedImageOnThePasteboard`: four turns; `testAccessibilityActionsMoveABoxAndTheCrop`: the Crop area).
  Run: `verify.sh launch <branch> ShottUITests/OneThumbTests` (and `ShottUITests/EditorFlowTests`).
- Not driven by any test yet: `crop.aspect.*`, `crop.reset` and a corner drag. A journey for them needs a new test; say "not verified" until it exists.

## Gotchas

- Crop is a mode, so the top bar's Back (`editor.done`, label "Back") and Copy are replaced; on a phone on its side
  (`rail` layout) Cancel and Done are icon buttons with the same identifiers.
- The tests read `crop.rotate` after a half-second pause (`Thread.sleep`) so the `gif-crop-0N` frames show the turn; a wait on `editor.size` is the better assertion.
- The crop is burned in at render time only; the preview capture shows the frame, the export is proven by the render tests.
