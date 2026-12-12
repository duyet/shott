# Share extension

"Edit in Shott" in the Photos share sheet opens the same editor as the app inside the extension. Copy renders there, keeps
the edit in Recent through the shared App Group, and closes the sheet; the app's Home lists it on its next launch.

## Sub-features

- `share.open`: Photos, a photo, Share, "Edit in Shott" opens `editor.canvas` with `export.copy` on screen.
- `share.dock`: the dock starts folded in the extension; a tap on the page around the picture (`app.tapMargin()`) shows it.
- `share.backdrop`: the wallpapers (`wallpaper.sorbet`) are read from the containing app's bundle; `tapSwatch` picks one.
- `share.copy`: Copy closes the sheet and saves the edit to the shared Recent.
- `share.recent`: after Copy, the app's `recent.0` exists.

## How to get to it (user POV)

- Photos, open a photo, tap Share, choose "Edit in Shott".

## Driving it with XCUITest on CI

Preconditions: CI adds a screenshot to Photos (`xcrun simctl addmedia ... docs/launch/readme/editor.png` in the "Boot the simulator" step) and marks the keyboard tips seen.
The test launches Shott once with `["-uitest"]` so the system registers the extension, then drives `com.apple.mobileslideshow`.
- Photos: dismiss What's New (`Continue`) and the notification alert (SpringBoard's "Don..." button). Tap the newest photo by normalized coordinate (the tiles are not hittable), then the `Share` button.
- Action: the element labelled "Edit in Shott"; swipe up if it is not hittable, then tap it.
- Editor: `photos.descendants(matching: .any)["editor.canvas"]` exists within 20 s; `export.copy` exists; `tool.redact` does not (dock folded).
- Dock: `photos.tapMargin()`. Result: `tool.redact` exists, as do `tool.backdrop`, `tool.crop`, `tool.draw`, `tool.arrow`, `export.copy`, `editor.done`.
- Wallpaper: `photos.openTool("backdrop")`, `photos.tapSwatch("wallpaper.sorbet")`; result: the swatch reads selected. `closeTool("backdrop")`.
- Copy: tap `export.copy`. Result: `tool.redact` no longer exists (the sheet closed).
- Recent: relaunch Shott with no arguments (consent card shows: tap `consent.decline`). Result: `recent.0` exists.
- Class: `ShareExtensionTests` (`testEditInShottFromPhotosOpensTheFullEditor`). Run: `verify.sh launch <branch> ShottUITests/ShareExtensionTests`.
  Captures: "1 Photos" to "6 Recent in the app", plus "Share-sheet-wallpaper".

## Gotchas

- The extension's UI belongs to Photos, so every query is on the `photos` application object, not on Shott's.
- The extension does not run under `-uitest`, so its dock is folded as for everyone; a missing `tool.*` right after opening is expected, not a bug.
- The last relaunch must pass no `-uitest`, and so meets the first-launch consent card: answer `consent.decline` first or `recent.0` is below the screen and never built.
- Photos' state leaks between attempts: the test terminates and relaunches Photos first so a retry does not start inside its photo viewer.
- The extension is ended by iOS at about 120 MB; CI cannot show that, so memory behavior is not verified here.
- The sheet's tray is narrower than the app's; swatch rows need `tapSwatch`, not `tap()`.
