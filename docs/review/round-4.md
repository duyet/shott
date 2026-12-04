# Review round 4

Reviewed at `32345fd` (v0.1.16), main CI run 47263403127 (green: 307 unit tests, 28 UI tests, no retry). Read: the app, kit and extension source, `project.yml`, `App/Resources/PrivacyInfo.xcprivacy`, `scripts/asc_metadata.json`, `site/`, and the `ui-screenshots` captures of that run. Nothing here ran on a phone. Every number is from the CI runner.

Rule for this round: only P1 and P2 problems an agent can fix without the owner, a phone or App Store Connect. Five passed that bar. No P1 was found. Items closed in round 3 or marked owner-only or rejected in `plans/README.md` are not repeated.

## Checklist

- [ ] **R4-1** · UI/UX · P2 · The Hide panel cuts its hint in half in its default state. Blur is the default style, so the strength slider row shows, and the content is then taller than the 340 point panel. The hint is the last row and is cut through the middle of its line. It fits only when the style has no slider. Round 3 U12 made the hint one sentence, but the cut is still there. The accessibility audit also flags this text. **Done** (`e40b570`, CI green 47277384091).
  - Evidence: `App/Editor/Panels/RedactPanel.swift:30-32,98` (hint is the last row of the scroll view); `App/Editor/RedactControls.swift:7,211-214` (slider only for blur and pixelate); `App/Editor/EditorModel.swift:45` (`.redact: 340`); captures `1-Redact-panel.png`, `Hide-panel-dark.png` (cut) against `4-Redact-panel.png` (whole).
  - Fix: do not make the panel taller (rejected in `plans/README.md`). Leave the hint out while `style.takesStrength` is true, or move it to a caption on the title row. Add a UI test that opens Hide with blur picked and asserts the last visible row is whole (the hint is either absent or its frame is inside the sheet).
  - Files: `App/Editor/Panels/RedactPanel.swift`, `Tests/ShottKitTests/RedactPanelHintTests.swift`, `UITests/RedactFlowTests.swift`.

- [ ] **R4-2** · UI/UX · P2 · After Copy, Home offers to paste the picture Shott just copied. Copy writes the PNG to the clipboard and returns to Home. Home shows the wide Paste card whenever the clipboard has an image, so the top card now offers Shott's own export, and a tap would open the finished picture as a new screenshot (a backdrop on a backdrop). The edit is already in Recent just below. **Done** (`a8d5605, adcd703`, CI green 47277384091).
  - Evidence: `App/Editor/EditorView.swift:468` (pasteboard write), `App/Home/HomeView.swift:178,303-306,338-341`; capture `8-Back-home.png`.
  - Fix: after Shott's own write, save `UIPasteboard.general.changeCount` under a new `SettingKey` in `SharedContainer.defaults` (the extension copies too). In `refreshClipboard`, show the card only when `hasImages` is true and `changeCount` differs from the saved one. Reading `changeCount` shows no paste prompt. Add a UI test: Copy, then Home has no Paste card. Update the Home sentence in `AGENTS.md` and step 2 of the review notes only if their wording no longer holds.
  - Files: `App/Home/HomeView.swift`, `App/Editor/EditorView.swift`, `ShottKit/Shared/SettingKey.swift`, `UITests/HomeTests.swift`, `AGENTS.md`.

- [ ] **R4-3** · perf · P2 · Done and Copy in the share sheet wait up to 2 seconds for the analytics request. When the user agreed to share usage, the extension races the PostHog upload against a 2 second sleep before it calls `completeRequest`. On a slow or blocked network the sheet stays open for the full 2 seconds after the tap. Not timed on a phone; the wait is in the code. **Done** (`076a37c`, CI green 47277384091).
  - Evidence: `ShottAction/ActionViewController.swift:58-72`; `App/Analytics/Analytics.swift:186-193` (10 s request timeout), `305-315` (`flush`).
  - Fix: on close, write the unsent events to a file in the App Group folder and call `completeRequest` at once. The app reads and sends that file on its next activation, under the same consent check. Unit test: events queued in the extension are sent by the app, and none are sent without consent.
  - Files: `ShottAction/ActionViewController.swift`, `App/Analytics/Analytics.swift`, `Tests/ShottKitTests/AnalyticsTests.swift`.

- [ ] **R4-4** · perf · P2 · A slider step over a blurred photo or wallpaper costs about 1.1 s on CI, against 39 ms for a gradient. Round 3 P6 added the number; this is what it shows. Every padding, shadow or corner step redraws the 2048 px picture into a layer and runs the Core Image blur again, and `RenderCache` keeps nothing of the backdrop. The budget is 1500 ms, so the test passes with little room. **Done** (`05ff44b`, CI green 47277384091).
  - Evidence: CI log `perf photo_backdrop_step_ms=1145`, `perf cached_preview_ms=39`; `ShottKit/Render/BackdropRenderer.swift:94-116`; `Tests/ShottKitTests/RenderPerfTests.swift:156-178`.
  - Fix: first print the time of the blur and of the picture draw apart, then keep the costly one. The likely change: blur the picture once at a fixed size (long side `blurLayerSide`, sigma as a share of that side), keep it in `RenderCache` by fill id and blur, and aspect-fill it into each canvas. Preview and export still share the path. Lower the budget to hold the gain, and keep `aCachedRenderIsTheSamePicture` style checks for a photo fill.
  - Files: `ShottKit/Render/BackdropRenderer.swift`, `ShottKit/Render/RenderCache.swift`, `ShottKit/Render/Renderer.swift`, `Tests/ShottKitTests/RenderPerfTests.swift`, `Tests/ShottKitTests/BackdropTests.swift`.

- [ ] **R4-5** · site · P2 · The site shows no picture of the lead feature. The store text leads with hiding private details, and `screens.yml` already writes `redact.jpg` and `text.jpg` to `site/public/screens` on every run. The home page uses only `home.jpg`, `editor.jpg` and `backdrop.jpg`, so the two files ship unused and a visitor never sees a hidden detail or copied text. **Done** (`12829c2`, CI green 47277384091).
  - Evidence: `site/src/pages/home.tsx:7-11`; `scripts/appstore_screens.py:41-42`; no other use of `/screens/` in `site/src`.
  - Fix: show `redact.jpg` (and `text.jpg`) on the home page, next to the copy that describes hiding and copying text, with alt text that says what the capture shows. Check the page at phone width, then deploy.
  - Files: `site/src/pages/home.tsx` (and its styles if the layout needs them).

## Workers (disjoint files)

- Panels: R4-1.
- Home and Copy: R4-2 (the only one that edits `EditorView.swift`, `HomeView.swift`, `AGENTS.md`).
- Extension and analytics: R4-3.
- Render: R4-4.
- Site: R4-5.

## Checked, nothing to fix

- App Store review risk: no new problem in the code, `project.yml` plist keys, the privacy manifest or `scripts/asc_metadata.json`. Name 25, subtitle 22, keywords 97 and promo 169 characters are inside the limits. The description's claims (16x zoom, 18 gradients, 12 wallpapers, Shortcuts action, add-only Photos, consent before analytics) match the code.
- Correctness: `Renderer`, `RenderCache`, `Redactor` and its styles, `SensitiveText`, `TextFinder`, `RecentStore`, `PhotoBackdropStore`, `History`, `Layout`, selection geometry and the export path were read and no leak or wrong result was found.

## Left out on purpose (P3 or not proven)

- A failed export always says "Couldn't hide the redacted areas" and logs reason `redaction`, even when the PNG encode failed (`App/Editor/EditorModel.swift:465-475`, `App/Editor/EditorView.swift:532-539`). Wrong text on a rare path.
- Opening a Recent has no loading state or guard against a second tap (`App/Home/HomeView.swift:97-108`); picking several photos shows no progress (`App/Editor/Panels/BackdropPanel.swift:348-364`). Not seen to fail.
- `site/index.html:7-8` theme-color is not the page color; a stale comment at `site/src/pages/support.tsx:48`. Cosmetic.
- Audit lines for the Backdrop panel ("text clipped", "contrast nearly passed") are about larger text sizes and were not seen in the captures.

## Not reviewed

`ShottKit` files `Tint.swift`, `PixelBuffer.swift`, `Orientation.swift`, `TextJoin.swift`, `CropGeometry.swift`; the UI test sources; `scripts/asc_metadata.py`; the workflows; `docs/launch/app-store.md`.
