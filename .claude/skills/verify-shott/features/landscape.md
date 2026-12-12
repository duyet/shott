# Landscape

An iPhone on its side. Home keeps a readable column; the editor's `rail` layout puts Back, Undo, More and Copy in a column at
the trailing edge and the six tools in a column at the other, with the tray beside them, so the picture keeps the short height.

## Sub-features

- `landscape.home`: `home.photos` and `home.openFile` are hittable on its side.
- `landscape.rail`: every `tool.*`, `export.copy` and `editor.done` (Back) are hittable; `editor.canvas` is taller than 70% of the short side.
- `landscape.tray`: Backdrop, Draw, Text and Hide open their tray beside the tools; no sheet, the canvas stays in reach.
- `landscape.draw`: one finger draws on `editor.drawSurface` in landscape.
- `landscape.text`: Text types in `note.field` clear of the keyboard; `note.doneTyping` (via `app.finishTyping()`) ends it.
- `landscape.multi`: with several screenshots, `strip.image.2` sits in the tray beside the tools.

## How to get to it (user POV)

- Turn the phone on its side, on Home or in the editor.

## Driving it with XCUITest on CI

Preconditions: `["-uitest"]` for Home, `["-fixture", "-uitest"]` or `["-fixtureSeveral", "-uitest"]` for the editor; the iPhone simulator.
- Turn: `XCUIDevice.shared.orientation = .landscapeLeft` after launch, then wait on `editor.canvas` or `home.photos`.
- Reach: assert `isHittable` on each `tool.backdrop|crop|redact|draw|arrow|text`, `export.copy` and `editor.done`.
- Height: `editor.canvas` height greater than 0.7 of `min(window.width, window.height)`.
- Tray: `app.openTool("backdrop")` then the canvas is hittable; `app.openTool("redact")` then `app.tray` exists and the other tools are still hittable.
- Draw: open Draw, drag at dy 0.47 in `editor.drawSurface`. Result: `editor.stroke.0` exists.
- Text: `app.openTool("text")`, wait for `editor.note.0` and `note.field`, type, check the field's maxY is above `app.keyboards.firstMatch`, `app.finishTyping()`.
- Copy: `export.copy`. Result: `recent.0` exists.
- Class: `LandscapeTests` (`testHomeAndEditorOnItsSide`, `testOneThumbOnItsSide`, `testSeveralScreenshotsOnItsSide`).
  Run: `verify.sh launch <branch> ShottUITests/LandscapeTests`. Captures are named "Landscape ...".

## Gotchas

- The simulator keeps its orientation between tests: the class turns it back in `tearDown`. A new test in another class that turns the phone must do the same.
- Capture with `XCUIScreen.main.screenshot()` (the class's `attachScreenshot`), not `app.screenshot()`: the app's is cut to the upright frame on its side. Keep the "Landscape ..." prefix or `scripts/appstore_screens.py` takes it for an iPhone slide.
- The first keyboard shows a slide-to-type tip; CI marks it seen and the test taps `Continue` if it still shows.
- The class skips on an iPad (`setUpWithError`); the iPad's own sideways pass is in `IPadTests/testEachToolOpensInTheDockThenCopies`.
