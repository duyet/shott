# Plan 023: Dead code, one-caller wrappers, duplicated helpers and comments that restate code are gone, module by module

> **Executor instructions**: Follow this plan step by step. Run every verification and confirm the expected
> result before the next step. If anything in "STOP conditions" occurs, stop and report. Do not improvise.
> The swarm manager maintains `plans/README.md`; report your result to the manager.
>
> **Drift check (run first)**: `git diff --stat bc7bbed..HEAD -- App ShottKit ShottAction Tests`
> If an in-scope file changed since this plan was written, compare the "Current state" excerpts with the live
> code first. A mismatch is a STOP condition.

## Status

- **Priority**: P3
- **Effort**: M
- **Risk**: LOW
- **Depends on**: each worker applies its section after its own plans (013-022)
- **Category**: tech-debt
- **Planned at**: commit `bc7bbed`, 2026-12-04
- **Worker**: all six, each in its own files

## Why this matters

This is operator step 2. The code works, but it carries unused cases, wrappers with one caller, the same small
helper written three times, and comments that repeat the line under them or are no longer true. Each one is a
place where the next change goes wrong. Nothing here changes what a user sees. **Never remove a user-facing
feature, a test seam, or a comment that says why.**

## How to use this plan

- Each worker applies only the section for files it owns (see the swarm partition in `plans/README.md`), as its last task, in one commit per module: `refactor(<module>): ...`.
- A `/pstack:no-comments` worker can apply the comment lists as written.
- Before deleting a symbol, re-run the grep given for it. If it has a caller that this plan does not list, keep it and report.
- Line numbers are from commit `bc7bbed`. Earlier plans move lines; find by symbol name.

## Commands you will need

There is no Mac and no local Swift compiler. GitHub Actions is the compiler. Do not try `swift build`.

| Purpose | Command | Expected on success |
|---|---|---|
| Rule check | `scripts/check-rules.sh` | prints `rules ok` |
| Compile, unit and UI tests | `gh workflow run ci.yml --ref <ref>`, then `scripts/ci-watch.sh <run-id>` | exit 0 (every job green) |
| Read failed assertions | `gh run view <run-id> --log | grep -n "error:"` | the failing lines |
| Style | CI runs `swift-format`; on failure apply `swift-format.patch` from the run's artifact | CI lint job green |

macOS runners are scarce. Batch your steps into one CI run. Ask the manager before dispatching more than two runs.

## Rules for comments

Delete a comment when it restates the declaration or the next line. Rewrite it when it is false. Keep it when it
says why, records a past bug, or states a rule a reader could break (most `///` comments in `ShottKit` do). Keep
the "it is gone" guards in UI tests (`UITests/HomeTests.swift:21,40,52`, `UITests/RedactFlowTests.swift:72`), the
test seams (`RenderCache.burns`, `RenderCache.turns`, `PixelBuffer.init(width:height:bytes:)`) and the `UTType` imports.

## W6: App/Design, Toolbar, ToolCoach, Panels (Backdrop, Crop, Text), CropGeometry, Export, ShottKit/Render/Layout, ShottKit/Redact

Dead (verified with `rg` at `bc7bbed`: definitions only, no use):

| What | Where | Check before deleting |
|---|---|---|
| `Doodle.Name.shot`, `.camera`, `.sparkle`, `.cameraBold` and their four imagesets | `App/Design/Doodle.swift:5-9`, `App/Resources/Assets.xcassets/Doodles/` | `git grep -n "Doodle(" -- App ShottAction` shows one use, `Doodle(doodle, size: 96)` in `HomeView.swift:477`; find which names `HomeView` passes (`git grep -n "doodle:" App/Home`) and keep those. `design/doodles/doodles.py` regenerates the imagesets and `design/mockups/build.py` uses `camera-bold` and `shot`: remove the same names from `doodles.py`'s export list or the next run brings them back. If that is not a one-line change, keep the imagesets and delete only the enum cases. |
| `Theme.Pastel.sage`, `.coral`, and `CaseIterable` on `Pastel` | `App/Design/Theme.swift:28-40` | `git grep -n "\.sage\|Pastel\.coral\|Pastel\.allCases"` (`ThemeTests.swift` may iterate; if it does, keep `CaseIterable`) |
| `Theme.onAccent` | `App/Design/Theme.swift:17-18` | `git grep -n "onAccent"` |
| `extension RedactStyle { var pastel }` | `App/Editor/Toolbar.swift:15-24` | `git grep -n "\.pastel"` shows only `EditorTool.<tool>.pastel` uses |
| `View.card(_:)` | `App/Design/Doodle.swift:67-72` | `git grep -n "\.card(" -- App ShottAction` |
| third parameter `tail` of `Theme.headline` | `App/Design/Theme.swift:56-61` | no call passes three arguments (`git grep -n "headline("`) |
| `CropHandle: CaseIterable` | `App/Editor/CropGeometry.swift:34` | `git grep -n "CropHandle.allCases"` |
| `ContentUnavailableView("No Wallpapers Yet" ...)` branch | `App/Editor/Panels/BackdropPanel.swift:326-330` | dead: `BackdropPresets.wallpaperIDs` is a fixed non-empty list (`ShottKit/Presets/BackdropPresets.swift:35`) and `BackdropTests.swift:29` pins its contents. Delete the branch. |

Duplicates to fold (one helper, same behavior):

- Corner points: `knob` (`SelectionOverlay.swift:220-227`, W1's file) and `point(of:in:)` (`Canvas.swift:376-383`, W1) and the corner lists (`SelectionOverlay.swift:205`, `Canvas.swift:364`, `SelectionGeometry.swift:45-50`). W6 adds `static let corners: [CropHandle]` and `func point(in rect: CGRect) -> CGPoint` on `CropHandle` in `CropGeometry.swift`; W1 switches its three call sites after.
- Aspect ratios and labels are written in `ShottKit/Render/Layout.swift:58-66`, `App/Editor/CropGeometry.swift:8-31` and `App/Editor/Panels/BackdropPanel.swift:588-597`. Keep the ratio in one place per type and derive the label from it.
- The soft ink capsule (`Theme.ink.opacity(0.07)` background) is rebuilt in `CropPanel.swift:23`, `BackdropPanel.swift:541`, `Toolbar.swift:155,191` (and in W2's `RedactPanel.swift:77`, `RedactControls.swift:260`, W4's `HomeView.swift:423`). W6 adds `static let softFill = ink.opacity(0.07)` to `Theme` and uses it in its files; W2 and W4 switch theirs after.
- `0...1` clamps: `ShottKit/Redact/Redactor.swift:120`, `Pixelate.swift:18`, `Tint.swift:34` can call `Layout.clamp` (`ShottKit/Render/Layout.swift:68`). `Tint.swift:12-19` and `:40-49` repeat the same conversion.

Comments: false, rewrite: `ToolCoach.swift:51` (says two seconds, the code waits 2.8), `Theme.swift:15`, `Theme.swift:44`, `ShottKit/Redact/Erase.swift:4-6`. Restating, delete: `Toolbar.swift:123,142,162`; `Export.swift:29`; `Doodle.swift:68`; `Theme.swift:9,87,98,109,114`.

## W1: Canvas, SelectionOverlay, SelectionGeometry

- The four "Move left, right, up, down" accessibility actions are written out at `SelectionOverlay.swift:115-118` and `Canvas.swift:264-267`, `:359-362`, `:66-69`. One private helper per file that takes a `(CGSize) -> Void` step.
- Switch to `CropHandle.corners` and `CropHandle.point(in:)` once W6 has added them.
- Comment, restating: `SelectionOverlay.swift:7`.

## W2: EditorModel, EditorView, RedactControls, RedactPanel, Models, Orientation

| What | Where | Action |
|---|---|---|
| `deselectRedaction()` | `EditorModel.swift:596` | dead (`git grep -n deselectRedaction` shows the definition only); delete |
| `clearRecognized()` | `EditorModel.swift:761` | only `EditorModelTests.swift:607` calls it. If the test can set up the same state another way, delete both the call and the function; else keep |
| `recognizeAll()` | `EditorModel.swift:743`, one caller `TextPanel.swift:24` (W6) | keep unless it only forwards; if it only forwards, report to the manager (two owners) |
| `joinRecognizedLines()` | `EditorModel.swift:757`, one caller `EditorView.swift:397` | inline if it is a one-line forward |
| two `EditorModel` inits repeat four default reads | `EditorModel.swift:210-242` | one private `init` they both call |
| "picked box or default" written three times | `RedactPanel.swift:83-85`, `RedactControls.swift:235-237`, `:277` | one computed value on `EditorModel`, for example `var activeRedact: (style: RedactStyle, scope: RedactScope, tint: RedactTint, strength: Double)` |
| Copy and Save handle the Photos result twice | `EditorView.swift:478-494`, `:516-532` | one private function |
| ink capsule button label built by hand | `EditorView.swift:346-351`, `RedactPanel.swift:56-67` | leave unless a shared style already exists in `App/Design` |
| `0...1` clamp | `Models.swift:201,214`, `EditorModel.swift:358,523` | leave `Models.swift` (it must not depend on `Layout`); use one private helper in `EditorModel` |

Keep `autoHides`, `copySavesToPhotos`, `copyKeepsEditing`: tests use them. Comments, restating: `EditorView.swift:149,276`; `RedactControls.swift:143,186`; `EditorModel.swift:109`.

## W3: SensitiveText, Renderer, BackdropRenderer, PhotoBackdropStore, RecentStore, Exporter, ImageLoader

- `maxPixel` on the provider path of `ImageLoader` (`load(from:maxPixel:pixelBudget:)` and the three private loaders, `ImageLoader.swift:76-161`): no app code passes it, only `ImageLoaderTests.swift:59`. `decode(_:maxPixel:)` is used by `PhotoBackdropStore` and stays. Remove the parameter from the provider chain and change that one test to assert on `pixelBudget`, or keep it if the test's intent (a small decode) cannot be kept another way.
- `RecentEdit.pixelSize` and `createdAt` (`RecentStore.swift:8` and nearby) are read only by tests, but they are part of the saved `document.json`. Keep the fields. Fix the comment at `RecentStore.swift:10` if it claims a use that does not exist.
- The image-header size read is written twice: `ImageLoader.swift:34-38` and `RecentStore.swift:142-146`. One `static func pixelSize(of source: CGImageSource)` in `ImageLoader`.
- `pngData` and `jpegData` share the destination boilerplate after plan 018 moves `jpegData` into `Exporter`: one private `encode(_:type:options:)`.
- Comment, false: `ShottKit/Render/Renderer.swift:4` lists "crop, then redactions, then backdrop" and leaves out the turn.

## W4: Home, Settings, Analytics, ShottAction

- `ActionRootView` wrapper and `import UIKit`: done in plan 019 step 5.
- `HomeView.swift:112-113`: the audit reports the same image encoded twice on one path. Read it; fold only if both encodes have the same input and format.
- Ink capsule in `HomeView.swift:408-414` and soft capsule at `:423`: use `Theme.softFill` once W6 adds it.
- Comments, restating: `HomeView.swift:436,490`; `App/Home/RecentRow.swift:36`. Review `Analytics.swift` comments with the rules above.

## W5: scripts, workflows, docs

- `scripts/site_screens.py`: deleted in plan 020 step 5.
- `scripts/__pycache__` must not be tracked: `git ls-files scripts/__pycache__` should print nothing; if it prints files, remove them from git and add the folder to `.gitignore`.

## Done criteria

- [ ] Each worker: CI green after its cleanup commit, and `scripts/check-rules.sh` prints `rules ok`
- [ ] `git grep -n "deselectRedaction\|onAccent\|ActionRootView"` prints nothing
- [ ] The UI screenshots in the `ui-screenshots` artifact are unchanged compared with the run before the cleanup (same screens, same look)
- [ ] No file outside the worker's own set changed

## STOP conditions

- The code at the locations in "Current state" does not match the excerpts.
- A verification fails twice after a reasonable fix attempt.
- The fix needs a file outside the in-scope list (another worker owns it). Report the exact change you need.
- A symbol listed as dead has a caller.
- A cleanup would change a pixel, a string a user sees, an accessibility identifier, or a saved file's shape.

## Maintenance notes

- The icon, `Mark`, `ActionIcon` and the favicons are never part of a cleanup (`AGENTS.md`).
- Not cleanup, so not here: splitting `EditorModel` (see plan 024).
