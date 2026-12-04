# Review round 3 (4 December 2026)

The third and last review of Shott, made at `ed63787` (the code of v0.1.14; `bf718c5` only adds the version and the changelog). It covers performance, every captured screen in light, dark and large text, App Store readiness, today's swarm commits (`git log --since=2026-12-03`), and the tests and CI. The format is round 2's: each item has an area, a priority (P0 would be rejected, loses data or is unsafe; P1 is a likely reviewer question, a broken flow or a privacy gap; P2 is a clear gap; P3 is nice to have), its files, its evidence and its status. Screenshot names are files in the `ui-screenshots` artifact of CI run 47213134076 (65 captures, 294 unit tests, 26 UI tests, no retry). Nothing here was run on a phone: every claim is read in the code, seen in a capture or read in a CI log, and says which.

Round 2's fixes were checked first. R6 and R7 hold: no word can be read in `3-Box-pixelated.png` (fine end) or `3-Box-blurred.png` (soft end). The inline bar (`2-Box-drawn.png`), the movable bar (`Bar-before.png`, `Bar-moved.png`, `Bar-double-tap.png`), drawing while zoomed (`Box-drawn-while-zoomed.png`), the 12 wallpapers (`Image-backdrops.png`), Clear recent edits and the dark switches (`Settings-dark.png`) all show what plans 013 to 024 say. The core loop is inside its limit: Paste then Copy is 2 taps, and Photos, pick, Backdrop, Done, Copy is 5, because opening Backdrop applies one (`App/Editor/EditorModel.swift:301-310`).

Totals: 0 fixed in this round (review only), 16 open in 5 workers, 12 with the owner. No P0. Two P1 items are open, both in CI, and both block the next release from showing the right pictures.

## Closed since round 2

- [x] **S2** · tests. A UI test turns the Copy switches on and copies. Evidence: `UITests/EditorFlowTests.swift:102-145`, `Settings-switches-on.png`, `Copied-with-the-switches-on.png`.
- [x] **A10** · App Store submission. The listing says "No tracking across apps" and that Shott asks before it shares usage. Evidence: `scripts/asc_metadata.json` (PRIVATE BY DESIGN).
- [x] **A11** · App Store submission. The dead "No Wallpapers Yet" copy is gone (no match in `App/`), and App Store Connect took the 1206x2622 set as `APP_IPHONE_61`: "replaced 8 with 8 screenshots, all COMPLETE" in App Store metadata run 47223081424.
- [x] **A16** · App Store submission. The consent card names the hide style, the backdrop kind and the time bands, and links the policy. Evidence: `App/Home/HomeView.swift:390-404`.
- [x] **A7** · App Store submission. The age rating step ran: "[OK] agerating" in run 47223081424. The owner only needs to see 4+ on the version page.
- [x] **Y9** · accessibility. The audit names each element now. What it still reports is U12 below.
- Issue #20 (draw while zoomed, movable bar) is closed. Issue #18 stays with the owner.

## Needs the owner

- [ ] **A1** · App Store submission · P1. Carried, and confirmed today: "appStoreReviewDetail: SKIPPED, Apple requires contactFirstName, contactLastName, contactPhone" in run 47223081424. The reviewer gets no notes, so nothing tells them that auto-hide blurs text on open or how to find "Edit in Shott". Owner: set the three contact values. Evidence: `scripts/asc_metadata.py:102-108`. Status: needs the owner.
- [ ] **X19** · crash · P1. Carried, and raised: the share extension's memory on Copy has never been measured. By arithmetic a Copy with a wallpaper holds the source (24 MB at 6 MP), the burned shot (24 MB), the export (48 MB at 12 MP, `ShottKit/Render/Renderer.swift:48`), one decoded 2048x2048 wallpaper (16 MB, every file in `Assets.xcassets/Wallpapers`), the preview and the PNG, next to a Vision pass, against a limit of about 120 MB. Owner: share a 12 MP photo to "Edit in Shott", pick a wallpaper, hide a line, Copy, and read the `memory` log line. Do this before the App Store submission. Evidence: `ShottAction/ActionViewController.swift:26-27`. Status: needs the owner (a phone).
- [ ] **T4** · tracking · P1. Carried: add Performance Data to App Privacy in App Store Connect. Both manifests declare it (`App/Resources/PrivacyInfo.xcprivacy:48-59`, the extension's file is identical). Status: needs the owner.
- [ ] **A3** · App Store submission · P1. Carried, unverified: the signed IPA keeps the App Group on the app and the extension. Status: needs the owner.
- [x] **A13** · App Store submission · P1. Carried: the README's Shottr paragraph. Status: done (no Shottr text left in README or site).
- [x] **W12** · workflow · P2. v0.1.14 was tagged and uploaded (TestFlight run 47219057234, 22:36 UTC) while CI on its commit was still running (run 47218996885, in progress at 23:08 UTC). The code was green one commit earlier, so no harm was done this time. This is plans/README owner item 4 (a release gate), with its first real case. Status: done (2f0a99d).
- [x] **U14** · UI/UX · P2. `9-Pasted-copy.png`: a copied Shott export, pasted back, opens with the remembered backdrop around the backdrop it already has. This is plans/README owner item 2 seen in a capture. Recommended with it: Remove remembers "no backdrop". Evidence: `App/Editor/EditorModel.swift:216-223,318-326`. Status: done (ce8d907).
- [ ] **A14** · App Store submission · P2. Carried: the site's main button says "Try the beta" and points at TestFlight (`site/src/pages/home.tsx:91-96`). Change it on release day. Status: needs the owner.
- [ ] **A8** · App Store submission · P2. Carried: PostHog "Discard client IP data" and 12 months retention. Status: needs the owner.
- [ ] **T5** · tracking · P2. Carried: PostHog SQL through the MCP. Status: needs the owner.
- [ ] **U2** · UI/UX · P2. Carried: issue #18 needs the tester's screenshot. The dark captures of this run show nothing wrong on Home, the editor, the Backdrop panel or Settings except U11. Status: needs the owner.
- [ ] **W7** · workflow · P2. Carried: macOS runners. The last main run waited 5 minutes for a runner and the release commit's run waited 10. Status: needs the owner.

## Open

### Worker A: infra, store and site

Files: `.github/workflows/ci.yml`, `scripts/appstore_screens.py`, `scripts/store_kit.py`, `scripts/check-rules.sh`, `site/src/pages/support.tsx`, `docs/launch/app-store.md`. No macOS run is needed except for W11 and S6, which ride on any other worker's run.

- [x] **W10** · workflow · P1. The Screens workflow fails on every green main run since `6290ce4`: `KeyError: 'sage'`. The store slide "dark" asks for the pastel `sage` (`scripts/appstore_screens.py:73-74`), `store_kit.py` reads the pastels out of `Theme.swift` (`scripts/store_kit.py:36-44`), and `6290ce4` removed `sage` there as unused. So the App Store screenshots, the README captures and the site screens are those of run 47198674368, before the zoom, bar and Area fixes, and the 22:59 UTC metadata upload sent that old set. Proposal: give the slide a pastel the app has, then add a lint-job step that loads `SLIDES` and fails when a slide's pastel or capture pattern has no match, so an app refactor cannot break the store pictures unseen. Run `gh workflow run screens.yml` after the fix. Evidence: Screens runs 47218747804 and 47211673586 (failed), `git show 6290ce4 -- App/Design/Theme.swift`. Status: done (`4466802`, CI green 47252460609).
- [x] **W11** · workflow · P1. The `build-test` job has 30 minutes and used 26.5 (22:07:40 to 22:34:10 in run 47213134076). The UI tests alone took 12.5 minutes (749 s for 26 tests) of their 20. One UI test that needs its retry, or a slow runner, ends the job and turns main red with no failing test. Proposal: 45 minutes for the job, 30 for the UI step. Evidence: `.github/workflows/ci.yml:76,161`, the step times of run 47213134076. Status: done (`ad46ded`, CI green 47252460609).
- [x] **S6** · tests · P2. The perf tests print `perf preview_ms=...` lines (`Tests/ShottKitTests/RenderPerfTests.swift:29,145`), and round 1 said to read them in the CI run. They are not there: the unit step keeps the last 120 lines of the log (`ci.yml:157`) and the job log of run 47213134076 has no `perf` line. Nobody can see a slow-down that stays under the budget. Proposal: a step like the accessibility report that greps `^perf ` from `test-unit.log` into the summary. Evidence: `grep -c perf` on the job log gives 0. Status: done (`ad46ded`, CI green 47252460609).
- [x] **A17** · App Store submission · P2. The support page, which is the listing's Support URL, tells users to "Tap the button beside the switch to choose Blur, Pixelate, Redact or Erase". Since v0.1.13 the styles are inline, and the only button beside the switch is Delete (`2-Box-drawn.png`). Proposal: say what the bar shows, as the review notes do. Evidence: `site/src/pages/support.tsx:12`, live at https://shott.duyet.net/support/ (200). Status: done (`bcb019e`, CI green 47252460609).
- [x] **A18** · App Store submission · P2. The store set repeats itself and leaves out its lead feature. Slides 06, 07 and 08 are all Home, slides 01 and 04 are the same editor on the same gradient, and no slide shows auto-hide, which is the first sentence of the promotional text, or a wallpaper. Proposal: slide 07 from `2-Auto-hidden.png` ("Hid 1 private detail"), slide 08 from `Editor-dark.png` or `Backdrop-dark.png`, and slide 02 or 04 from `Image-backdrops.png`. Do it after W10, and after U11 if slide 08 stays on Home. The captions are the owner's to veto. Evidence: `docs/launch/appstore/iphone-69/01-08`, `scripts/appstore_screens.py:56-75`. Status: done (b766f7b, slide 07 fixed by c1b2bac).

### Worker B: kit and its tests

Files: `ShottKit/Recents/RecentStore.swift`, `Tests/ShottKitTests/RecentStoreTests.swift`, `RenderPerfTests.swift`, `SensitivePerfTests.swift`, and only if a new budget fails `ShottKit/Render/BackdropRenderer.swift` or `ShottKit/Recognize/TextFinder.swift`.

- [x] **X24** · privacy · P2. A Recent that is decoded smaller keeps its boxes on the right pixels, but not what a text box remembers as drawn: `RecentStore.scaled` scales `rect` and the word boxes and leaves `drawn` (added today in `f14f833`) in the old pixel size. Switching that box to Area then hides `selected.drawn` (`App/Editor/EditorModel.swift:544`), which is the wrong place, and the words it hid can show. It needs a source over 6 MP edited in the app and reopened in the share extension through the stack button, so it is rare, but the result is a leak. `Orientation.rotateCW` does carry `drawn`. Proposal: scale `drawn` outward like `rect`, with a test that fails without it. Evidence: `ShottKit/Recents/RecentStore.swift:168-173` (read in code). Status: done (`d200f4a`, CI green 47252460609).
- [x] **P6** · perf · P2. Three paths have no number, and two were made hot by v0.1.14. (1) Past 1.5x zoom the preview is the full export (`App/Editor/Canvas.swift:242-245`), and a finger can now move a box there, so every drag step composes the whole canvas with its backdrop and shadow. (2) A backdrop slider step with a wallpaper redraws a 2048x2048 image at high quality, the Core Graphics shadow and, with blur, a Core Image pass (`ShottKit/Render/BackdropRenderer.swift:94-116,193-211`). (3) The look for private details reads the whole picture at Vision's accurate level with text down to 12 pixels (`ShottKit/Recognize/TextFinder.swift:29-34,103`), and Copy waits for it (`EditorModel.settle`); the budget in `SensitivePerfTests` is for a screenshot, not a 12 MP photo. Proposal: one timing case each, with a budget, and change code only where a case fails. Plans/README rejected a redesign of the preview path until it is measured; this is that measurement. Evidence: `Tests/ShottKitTests/RenderPerfTests.swift` (cases at 21, 134). Status: done (`dccc0e1`, CI green 47252460609).

### Worker C: canvas and gestures

Files: `App/Editor/Canvas.swift`, `App/Editor/SelectionOverlay.swift`, `UITests/RedactFlowTests.swift`.

- [x] **U10** · UI/UX · P2. A zoomed picture is not clipped to the canvas: it runs under the top bar and the status bar, so the clock and the size label sit on screenshot text. Evidence: `Box-drawn-while-zoomed.png`, `Box-drawn-after-a-pinch.png`, `App/Editor/Canvas.swift:90-98` (a `scaleEffect` with no clip). Proposal: clip the picture to the canvas area and keep the box's bar (`Canvas.swift:113`) outside the clip. Status: done (`ac86de9`, CI green 47252460609).
- [x] **X23** · UI/UX · P2. Unverified on a phone. A second finger cancels the hold-to-copy (`App/Editor/SelectionOverlay.swift:77-79`), but the first finger's next movement arms it again (`:282`, `:165`), because only `moved` and `didHold` guard it. A pinch with one finger held still for half a second would then copy the words under it and show "Copied 1 line" in the middle of a zoom, replacing what was on the clipboard. Proposal: do not arm the hold while a second finger is down or after the action was cancelled, with a UI test that pinches from a still finger. Status: done (`7991248`, CI green 47252460609).
- [ ] **U15** · UI/UX · P3. Unverified. `1-Redact-panel.png` shows a checkerboard strip to the right of the picture while the Hide panel opens. It is in no other capture, so it is a frame of the change from the old preview to the new one. Look at it only if a phone shows the same flash. Evidence: `App/Editor/Canvas.swift:75`. Status: open.

### Worker D: shell and the tour

Files: `App/Home/HomeView.swift`, `App/Settings/SettingsView.swift`, `App/Analytics/Analytics.swift`, `project.yml`, a new color set in `App/Resources/Assets.xcassets` (not the icon, `Mark` or `ActionIcon`), `UITests/HomeTests.swift`, `UITests/VisualTourTests.swift`.

- [x] **U11** · UI/UX · P2. In dark mode Home's Paste button is a gray capsule with white text and looks turned off. It is the system `PasteButton` tinted with the ink (`App/Home/HomeView.swift:370-376`), and the ink is near white in dark (`App/Design/Theme.swift:8`), while the system keeps the label white. It is the first control on the first screen, and it is in the store screenshot "Easy on the eyes after dark". Proposal: a tint that is dark in both appearances, checked on `Home-empty-dark.png`. Evidence: `Home-empty-dark.png`, `docs/launch/appstore/iphone-69/08-dark.png`. Status: done (`9112617`, CI green 47252460609).
- [x] **S4** · tests · P2. The first screen a reviewer sees has never been captured. Analytics is off under `-uitest` (`App/Analytics/Analytics.swift:215-220,260`), so the usage consent card never shows in a capture, in light, dark or large text. It is a long card above the entry tiles. Proposal: a launch argument that shows the card without sending anything, and captures of Home with it in light, dark and at the first accessibility size. Evidence: no `consent` capture among the 65; `UITests/ShareExtensionTests.swift:64-68` only dismisses it. Status: done (`1ff3dfe`, CI green 47252460609).
- [x] **S5** · tests · P2. Dark mode is captured for Home, the editor, the Backdrop panel and Settings only. The box's bar, the Hide panel, the Copied card, the stack sheet and the toasts have never been seen in dark, and U11 was found on the one dark Home capture. Proposal: add them to the dark tour (`UITests/VisualTourTests.swift:104-116`), in the same launch to keep CI time flat (W11). Status: done (`1ff3dfe`, CI green 47252460609).
- [x] **X25** · privacy · P3. Clear recent edits says "Recent edits cleared" when the picked photos could not be removed: the result of `removeAll` is dropped with `try?` and the count goes up anyway, under a comment that says the row tells the truth (`App/Settings/SettingsView.swift:118-125`). The alert and the privacy page promise the photos are gone. Proposal: count only when both removals worked. Status: done (`5c572eb`, CI green 47252460609).
- [x] **U13** · UI/UX · P3. The launch screen is the empty system one (`UILaunchScreen: {}`, `project.yml:45`), white in light, then Home's warm page replaces it. Proposal: a named page color in the launch screen dictionary, light and dark. Unverified on a phone. Status: done (`fb8d72b`, CI green 47252460609).

### Worker E: panels at large text

Files: `App/Editor/Panels/RedactPanel.swift`, `App/Editor/Panels/CropPanel.swift`, `App/Editor/Toolbar.swift`.

- [x] **U12** · accessibility · P3. What the audit and the large-text captures still show. In `Large-text-Hide-panel.png` "Add a box" and "Find private" share one row and their labels touch the capsule edges (audit: "Text clipped" on both). In `Large-text-Crop-panel.png` the Free chip's symbol runs into its word. At the default size the Hide panel's hint is cut through the middle of its second line when the strength slider shows (`1-Redact-panel.png`), and the audit reports "Contrast failed" on it. Plans/README rejected a taller Hide panel; this asks for less: stack the two buttons at accessibility sizes, give the chip its spacing, and cut the hint to the one sentence that fits, at full ink. Evidence: the Accessibility audit report of run 47213134076, `App/Editor/Panels/RedactPanel.swift:25-45,87-89`. Status: done (`aeacf5d`, CI green 47252460609).

## Swarm partition

Five workers, disjoint files, all on main. A file is under one worker only.

| Worker | Items, in order | macOS CI run |
|---|---|---|
| **A infra, store, site** | W10, W11, S6, A17, A18 | lint only; W11 and S6 are proved by the next macOS run |
| **B kit** | X24, P6 | one |
| **C canvas** | U10, X23, (U15) | one |
| **D shell and tour** | U11, S4, S5, X25, U13 | one |
| **E panels** | U12 | one, shared with C or D |

Order between workers: A lands W10 and W11 first, so every later green run refreshes the store pictures and has room to finish. A18 waits for D's U11. Nobody touches the icon, `Mark`, `ActionIcon`, the favicons, `CHANGELOG.md`, the images under `docs/launch` and `site/public/screens`, or `plans/`.

## Checked and found sound

- Privacy labels against the code: the events carry the app version, build, iOS version, device family and a random id (`App/Analytics/Analytics.swift:321-343`), nothing is queued before an answer (`:262-265`), an opt-out drops the queue and the id (`:279-287`), and the extension reads the answer on every event. Both manifests and `docs/launch/app-store.md` list the same four data types. T4 is the only gap, and it is in App Store Connect.
- Required-reason APIs: UserDefaults (CA92.1, 1C8F.1) and file timestamps (C617.1) are declared, and a search for boot time, disk space and keyboard APIs finds none.
- Listing against the app: 18 gradients and 12 wallpapers are in the bundle, the four styles, text or area, the QR reader, the share extension and the Shortcuts action exist, and there is no StoreKit code. The privacy, support, terms and home URLs return 200.
- Today's commits: the email, quoted-key and digest patterns (`1a6f7e4`), the extension render cap (`ddf8479`), the wallpaper blur at 1024 pixels (`3cfa0fe`), Clear with photos (`673c4ea`, except X25), the opt-out reload (`73cf456`) and the tap, move and resize gesture (`085b4d0`, except X23) read correct. Main was red for 20 minutes between `085b4d0` and `9c325e5` (a test helper that did not compile, run 47209706386); the swarm rule that main CI is the gate caught it.

## Not reviewed

- Nothing ran on a phone or a simulator here. X19, X23, U13 and U15 say so.
- `App/Editor/RedactControls.swift`, `Panels/BackdropPanel.swift`, `ToolCoach.swift`, `ShottKit/Redact/`, `ShottKit/Import/ImageLoader.swift` and `PhotoBackdropStore.swift` were read only where today's commits changed them.
- The `TestResults` bundles were downloaded but not opened: per-test times and the real perf numbers need `xcresulttool`, which needs a Mac. S6 fixes the second.
