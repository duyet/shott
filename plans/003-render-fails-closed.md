# Plan 003: The renderer fails closed on a turn it cannot make, and pads word boxes before the crop cuts them

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- ShottKit/Render/Renderer.swift ShottKit/Render/Orientation.swift App/Editor/EditorModel.swift Tests/ShottKitTests/RenderTests.swift`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: plan 002 (both edit `App/Editor/EditorModel.swift`; run 002 first to avoid conflicts)
- **Category**: bug (privacy)
- **Planned at**: commit `69949d2` (main, after round 2 and the Home top card landed), 2026-12-03

## Why this matters

`Renderer.render` is the only pipeline for preview and export, and `Redactor.apply` promises to fail closed. Two gaps let a render come out with boxes in the wrong place, or with less cover than the same box gets without a crop:

1. **Fail-open fallbacks.** `ShotDocument.orientedImage` returns the *unturned* source when the turn cannot be made, and `Renderer` falls back to the *uncropped* image when `cropping(to:)` fails. The redaction rects are in the turned, cropped frame, so in either case boxes land on the wrong pixels and nothing throws. Rare (it needs a bitmap allocation to fail), but it is a silent leak in the one place that must never leak.
2. **Padding after the crop.** A text box hides each word plus a margin of a quarter of the word's height (`Redactor.padded`), which covers descenders and anti-aliasing. `Renderer.cropLocalRedactions` clips each word box to the crop *first*, and the redactor pads the clipped box. A word cut by the crop edge gets a margin computed from its small visible part (as low as 2 px), and a word just outside the crop is dropped though its margin reaches in. The exported image then shows edges of letters that the same box hides when the shot is not cropped.

After this plan a turn or crop that cannot be made throws (export shows its existing "couldn't hide" failure), and a text box covers the same pixels inside the crop whether or not the shot is cropped.

## Current state

- `ShottKit/Render/Orientation.swift:38-52`:
  ```swift
      /// The source turned clockwise `quarters` times. Nil only when the pixels cannot be read.
      static func image(_ image: CGImage, quarters: Int) -> CGImage? {
          let turns = normalized(quarters)
          guard turns != 0 else { return image }
          guard var buffer = PixelBuffer(image) else { return nil }
          for _ in 0..<turns { buffer.rotateClockwise() }
          return buffer.makeImage()
      }
  }

  extension ShotDocument {
      var orientedSize: PixelSize { Orientation.size(source.pixelSize, quarters: quarters) }

      var orientedImage: CGImage { Orientation.image(source.cgImage, quarters: quarters) ?? source.cgImage }
  }
  ```
- `ShottKit/Render/Renderer.swift:8-18`:
  ```swift
      static func render(
          _ doc: ShotDocument, maxPixel: Int? = nil, photos: PhotoBackdropStore = .shared, cache: RenderCache? = nil
      ) throws -> CGImage {
          let crop = Layout.effectiveCrop(doc)
          func burn() throws -> CGImage {
              let turned = doc.orientedImage
              let full = PixelRect(doc.orientedSize)
              let cropped = crop == full ? turned : (turned.cropping(to: crop.cgRect) ?? turned)
              return try Redactor.apply(cropLocalRedactions(doc.redactions, crop: crop), to: cropped)
          }
  ```
- `ShottKit/Render/Renderer.swift:57-76`:
  ```swift
      /// Redaction rects are in the turned frame. The redactor sees the cropped image, so clip to the crop and shift.
      static func cropLocalRedactions(_ redactions: [Redaction], crop: PixelRect) -> [Redaction] {
          redactions.compactMap { redaction in
              guard let rect = local(redaction.rect, crop: crop) else { return nil }
              var result = redaction
              result.rect = rect
              if case .text(let boxes) = redaction.target {
                  result.target = .text(boxes: boxes.compactMap { local($0, crop: crop) })
              }
              return result
          }
      }

      private static func local(_ rect: PixelRect, crop: PixelRect) -> PixelRect? { ... clip, then shift ... }
  ```
- `ShottKit/Redact/Redactor.swift`: `apply` pads every text word box itself (`:23,33,39,46` call `padded`); `:124` `static func padded(_ box: PixelRect) -> PixelRect` uses `let pad = max(2, box.height / 4)`. Every `PixelBuffer` operation it calls (`blur`, `wash`, `roundCorners`, `erase`, `pixelate`) clamps its rect to the image first (`clamped(_:)` in `ShottKit/Redact/PixelBuffer.swift`), so a word box that sticks out of the image is safe to pass in.
- Callers of `orientedImage`: `Renderer.swift:13`, and in `App/Editor/EditorModel.swift` `:571` (`TextFinder.sensitiveBoxes(in: document.orientedImage)` in the auto-hide scan), `:606` (`wordBoxes`), `:630` (`recognize`). Line numbers in EditorModel shift after plan 002; find them with `grep -n orientedImage App/Editor/EditorModel.swift`.
- `Tests/ShottKitTests/RenderTests.swift:150-166` `redactionsAreClippedAndShiftedIntoTheCrop` — pins today's clip-and-shift; it must still pass (its text box at `(0,0,3,3)` stays dropped because even padded it does not reach the crop).
- Error type to reuse: `RedactorError.unreadablePixels` in `ShottKit/Redact/Redactor.swift:3-6`. `EditorModel.exportPNG` already turns any render error into `ExportError.redactionFailed` and the view shows a failure; nothing new is needed in the UI.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Lint (needs Docker) | `scripts/swift-format.sh lint` | exit 0 |
| Fix style (needs Docker) | `scripts/swift-format.sh fix` | rewrites files in place |
| Fix style without Docker | after a red lint job: `gh run download <run-id> -n swift-format-patch && git apply swift-format.patch` | patch applies |
| Push the branch for CI | `git push -u origin HEAD:advisor/003-render-fails-closed` | branch on origin |
| Start CI | `gh workflow run ci.yml --ref advisor/003-render-fails-closed` | "Created workflow_dispatch event" |
| Find the run id | `sleep 10; gh run list --workflow ci.yml --branch advisor/003-render-fails-closed -L 1 --json databaseId -q '.[0].databaseId'` | a number |
| Wait for CI | `scripts/ci-watch.sh <run-id>` | exit 0; every job `=success` or `=skipped` |
| Read failures | `gh run view <run-id> --log \| grep -E "recorded an issue\|error: -\[\|: error:" \| head -40` | (only on failure) |

There is no Mac. CI on GitHub Actions (`macos-26`) is the only compiler and test runner. A macOS run often queues for 20 minutes or more; one run per finished change is the norm, not one per step. `scripts/ci-watch.sh` reruns jobs cancelled for lack of a runner (up to 3 times) and exits 0 only when every job passed.

## Scope

**In scope**:
- `ShottKit/Render/Orientation.swift`
- `ShottKit/Render/Renderer.swift`
- `App/Editor/EditorModel.swift` (only the three `orientedImage` call sites)
- `Tests/ShottKitTests/RenderTests.swift`

**Out of scope**:
- `ShottKit/Redact/Redactor.swift` — keep padding inside `apply`; this plan changes what boxes the renderer hands it, not how it pads.
- The look of any redaction on an uncropped shot (must not change).
- `RenderCache` and the perf budgets.

## Git workflow

- Branch: `advisor/003-render-fails-closed`.
- Commits: semantic, matching `git log` (for example `fix(render): throw when a turn or crop cannot be made, and pad words before the crop`). Simple English, no "comprehensive". release-please builds the changelog from `feat` and `fix`. End each commit message with the attribution lines your operator requires.
- Push only this branch, to run CI. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: CI green on the branch, `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.

## Steps

### Step 0: Branch from current main

```bash
git fetch origin
git switch -c advisor/003-render-fails-closed origin/main
```

**Verify**: `git log -1 --format=%s` prints the latest main commit subject, and the drift check above printed nothing.

### Step 1: Make `orientedImage` optional

Change the extension in `Orientation.swift` to:

```swift
    /// The source turned `quarters` times. Nil when the pixels cannot be read: a caller must not fall back to the
    /// unturned source, whose pixels do not match the boxes.
    var orientedImage: CGImage? { Orientation.image(source.cgImage, quarters: quarters) }
```

Then fix every caller the compiler reports (CI build will list them; there are four):
- `Renderer.burn()`: `guard let turned = doc.orientedImage else { throw RedactorError.unreadablePixels }`.
- EditorModel auto-hide scan: if `document.orientedImage` is nil, take the existing failure path (the `catch` branch's notice "Couldn't look for private details. Tap the wand to try again." and `track(.failed)`, `return 0`). Restructure minimally, for example `guard let image = document.orientedImage else { ...failure...; return 0 }` before the `do`.
- EditorModel `wordBoxes(in:)`: nil image → return nil (the caller then hides the whole area, which is the safe side).
- EditorModel `recognize(_:)`: nil image → treat as no items (the existing "No text or QR code found there." notice).

**Verify**: `grep -rn "?? source.cgImage" ShottKit` → no output.

### Step 2: Throw when the crop cannot be made

In `Renderer.burn()` replace `(turned.cropping(to: crop.cgRect) ?? turned)` with a guard that throws `RedactorError.unreadablePixels` when `cropping` returns nil.

**Verify**: `grep -n "?? turned" ShottKit/Render/Renderer.swift` → no output.

### Step 3: Pad word boxes before clipping

In `cropLocalRedactions`, keep clipping `redaction.rect` (the outline) as today. For a `.text` target, map each word box like this instead of `local(_:crop:)`:
- keep the box only if `Redactor.padded(box)` intersects the crop (use `local(Redactor.padded(box), crop: crop) != nil`);
- shift it by `(-crop.x, -crop.y)` **without clipping**, keeping its full width and height.

The redactor pads the unclipped box with the margin of the whole word and clamps to the image, so the cover inside the crop matches the uncropped render. Update the doc comment of `cropLocalRedactions` to say word boxes are shifted, not clipped, and why.

**Verify**: `grep -n "Redactor.padded" ShottKit/Render/Renderer.swift` → 1 match.

### Step 4: Tests, then CI

Write the tests in "Test plan", lint, push, dispatch CI, wait.

**Verify**: `scripts/ci-watch.sh <run-id>` exits 0, and the log shows the new test names passed.

## Test plan

In `Tests/ShottKitTests/RenderTests.swift` (Swift Testing; model on `redactionsAreClippedAndShiftedIntoTheCrop`):

1. `aWordCutByTheCropKeepsItsWholeMargin` — a word box `PixelRect(x: 20, y: 10, width: 40, height: 40)` (pad = 10) under a crop starting at `y: 40`. Call `Renderer.cropLocalRedactions` and expect the text box to be `PixelRect(x: 20 - crop.x, y: 10 - 40, width: 40, height: 40)` (shifted, not clipped).
2. `aWordJustOutsideTheCropStillCoversItsMargin` — a word box ending 5 px above the crop's top with height 40 (pad 10): it is kept.
3. `aCroppedTextBoxHidesWhatTheUncroppedOneHides` (pixel test) — use `Fixtures.noise(width: 120, height: 120)` as the source, one text redaction (`.solid`, tint `.ink`, word box `PixelRect(x: 20, y: 10, width: 60, height: 40)`), and render the document twice with `Renderer.render`: uncropped, and with `crop = PixelRect(x: 0, y: 40, width: 120, height: 80)`. Compare the uncropped render's rows 40..<80 with the cropped render's rows 0..<40 using `Fixtures.pixels`: they must be equal. The uncropped bar covers original rows 0..<60 and columns 10..<90 (the box plus a 10 px margin). Before Step 3 the cropped render pads the clipped 10 px sliver by only 2 px, so it covers cropped rows 0..<12 and columns 18..<82, leaving noise in cropped rows 12..<20 and in the side margins, and this test fails.

There is no reliable way to make `PixelBuffer` allocation fail in a unit test; Steps 1 and 2 are verified by the compiler (the optional forces every caller to choose) and the greps.

## Done criteria

- [ ] `scripts/ci-watch.sh <run-id>` exits 0
- [ ] 3 new tests in `RenderTests.swift` pass; `redactionsAreClippedAndShiftedIntoTheCrop` still passes unchanged
- [ ] `grep -rn "?? source.cgImage\|?? turned" ShottKit` → no output
- [ ] `git diff --name-only origin/main` lists only in-scope files
- [ ] `plans/README.md` row 003 updated

## STOP conditions

- An excerpt does not match the live code (drift).
- Any existing pixel test in `RedactTests`, `TextBarTests` or `OCRTests` changes result: the uncropped look must not change.
- `aCroppedTextBoxHidesWhatTheUncroppedOneHides` passes before Step 3 (then the test is not measuring the margin; report).
- The compiler reports `orientedImage` callers outside the four listed.

## Maintenance notes

- New code that needs the turned picture must handle `orientedImage == nil` by failing, never by using `source.cgImage`.
- If text padding ever moves out of `Redactor.apply`, revisit Step 3: boxes would then be padded twice or not at all.
- Reviewers: check the blur bar radius for cropped text (it uses `bar.height`, now the whole word's), and that `roundCorners` on a bar crossing the crop edge looks acceptable in the CI `ui-screenshots`.
