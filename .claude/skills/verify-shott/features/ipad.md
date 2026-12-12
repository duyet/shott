# iPad

The same app on a 13-inch iPad simulator. Home sits in a centered column, the editor has no sheet and no side column (a
regular window is the `wide` layout: the dock and action row about 440 points wide and centered), in light, dark and on its side.

## Sub-features

- `ipad.home`: `home.photos` and `home.openFile` in light and dark.
- `ipad.dock`: each of the six tools opens its tray in the dock, centered in the window, with the tools still in reach.
- `ipad.nosheet`: with a tool open `editor.canvas` is hittable and `editor.tray` exists.
- `ipad.text`: Text types on the note itself, clear of the keyboard.
- `ipad.sides`: Hide in landscape keeps its tray whole in the window.
- `ipad.multi`: several screenshots, the strip and the layout controls above the dock.
- `ipad.store`: the App Store's iPad slides (`testStore*`), captures named "iPad Store <slide key>".

## How to get to it (user POV)

- Open Shott on an iPad, in any orientation or window size.

## Driving it with XCUITest on CI

Preconditions: `["-uitest", "-appearance", ...]` for Home, `["-fixture", "-uitest"]` for the editor, `["-fixtureSeveral", "-uitest"]`
for several screenshots (add `-fixturePrivate` for `testStoreHidden`). The class skips unless the device is an iPad.
- Home: `home.photos` exists, `home.openFile` is hittable.
- Editor: `editor.canvas` exists, `export.copy` is hittable.
- Tools: for each of `backdrop|crop|redact|draw|arrow|text`, `app.openTool(tool)`, then `app.tray` midX equals the window's midX within 12 points and `tool.redact` is hittable (not for Text).
- No sheet: open Backdrop, `editor.canvas` is hittable, every `tool.*`, `export.copy` and `editor.done` are hittable.
- Landscape: `XCUIDevice.shared.orientation = .landscapeLeft`, wait for `tool.redact` to be hittable, open Hide, the tray frame is inside the window.
- Copy: `export.copy`. Result: `recent.0` exists.
- Class: `IPadTests`. Run: `verify.sh launch <branch> ShottUITests/IPadTests`. The iPhone UI step then runs the class too, where every test skips; the `iPad UI tests` step is the real run and fails if no `IPadTests` case passed.
  The same class holds the iPad store captures (`testStoreBeautifulThenCopy`, `testStoreBackdrop`, `testStoreRedact`, `testStoreArrow`, `testStoreText`, `testStoreDraw`, `testStoreOpen`, `testStoreHidden`, `testStoreDark`) and `testSeveralScreenshots`.

## Gotchas

- Read the result from the iPad step's bundle, not the iPhone step's: a class that skipped everything passes the phone step.
- Name every iPad capture "iPad ..." or `scripts/appstore_screens.py` takes it for an iPhone slide.
- The tray's frame is the union of its children, so its midX is only a loose check (12 points); the tool row spanning the dock card is the tight centering check (2 points).
- The bar moves while the iPad turns: wait for `isHittable` (`expectation` on the predicate) before tapping after changing orientation; `tearDown` turns it back to portrait.
- A tap on the iPad's third gradient swatch once selected the fourth (CI runs 47521196000, 47524505162), so iPad tests use the gradient the Backdrop tool applies.
- An `only=` run that does not name `IPadTests` skips the iPad step entirely.
