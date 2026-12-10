---
name: verify-redaction-burn-in
description: Check that every redaction box still burns in and fails closed, by running the property test RedactionBurnInPropertyTests on CI against the real Renderer. Use for any change to ShottKit/Render (Renderer, Layout, Orientation, BackdropRenderer, Raster, MarkRenderer), ShottKit/Redact (Redactor, Blur, Pixelate, Erase, Tint, PixelBuffer), the geometry in ShottKit/Document/Models.swift (Redaction, RedactTarget, ShotImage crop, quarters, offset, Arrangement, Backdrop), crop or turn code, or multi-image placement.
---

# Verify redaction burn-in

**What is verified.** For generated edits, `Renderer.render(_:maxPixel:)` hides every box: the pixels under it in the
output are not the original ones (P1), a solid or erase box shows nothing of what it covers (P2), and a render either
throws one of the renderer's own errors or returns a picture that keeps P1 and P2 (P3).

**Harm.** A shared screenshot shows a secret the user hid under a box.

The check is `Tests/ShottKitTests/RedactionBurnInPropertyTests.swift` (Swift Testing). It is a property test on the
real renderer, not a proof: Swift has no verifier that runs here, and Core Graphics only runs on Apple platforms, so
it runs on CI's iPhone simulator.

## Properties (as stated in the file)

- **P1 Coverage**: inside every box, where it lands in the output, almost every pixel differs from the same edit
  rendered with no boxes, and a solid box shows its tint.
- **P2 Non-interference**: two pictures that differ only under a solid or erase box render to the same bytes.
- **P3 Fail closed**: every case either throws a `RedactorError` or `RasterError` or returns an image that keeps P1 and
  P2. A well-formed case that throws at all is reported as `THROW` (no leak, but the user cannot export).

## Bounds and assumptions

- Generated: 1 to 3 screenshots of 40 to 240 px a side, high-entropy noise in RGBA, BGRA, RGBX or gray; turns 0...3;
  full or partial crops; backdrop on or off (padding, inset, aspect, offset, solid or gradient fill); row, column, grid
  or cascade (tilted), gap, align, matched sizes, per-screenshot offsets; 0 to 3 boxes per screenshot of every
  `RedactStyle`, strength 0, 1 or random, preset and custom tints, Area or Text (1 to 2 lines of 1 to 3 OCR word boxes,
  `rect` = padded words as the editor makes it); boxes inside the crop, across its edges, on the picture's edges,
  partly or wholly outside; sometimes a `maxPixel` downscale. About 15% of cases are malformed on purpose: empty,
  outside, larger or overhanging crops, zero or negative box sizes, turn counts -3, -1, 4, 5, 7, 10, `maxPixel` 0, 1,
  2, 7, -3.
- Default run: seeds `0x5EED_0001`, `0xC0FF_EE42`, `0x2026_1210` x 40 cases, plus 4 anchors (`turnedCrop`,
  `eraseWholeCrop`, `cascade`, `scaledRow`). Each seed prints a `PBT seed=...` line with case, render and time counts.
- The oracle never asks the renderer where a box goes. It takes from `Layout.composition` only where each card lands
  (`imageRect`, `cardRect`, `rotation`): **layout arithmetic is trusted, not verified.** Everything else (the crop
  clamp, word padding `max(2, h/4)`, crop-to-card scale, tilt, output scale, and for P2 each source pixel's place after
  the turn, `(x, y) -> (H - 1 - y, x)` per clockwise quarter) is computed in the test from the document.
- Edge band: output pixels within 2.5 output pixels of a box's or crop's edge are not checked. "Almost every" allows
  checked/50 + 1 pixels to match by chance. A solid tint is byte-exact for one screenshot with no backdrop at its own
  size, and within 2 levels (4 more pixels in) otherwise. Pixels under a later card are skipped.
- P2 only takes a solid or erase box whose reach is 8+ px from every other box of its screenshot (an erase reads a 3 px
  ring; a blur next to it could smear the other box into that ring).
- Backdrops have no shadow and no rounded corners (`shadow`, `innerRadius`, `outerRadius` are 0), and no
  wallpaper or photo fill. No strokes, arrows or notes. No `RenderCache`.

## Not covered

- The throw branches in `Renderer.burned` (`unreadablePixels` when `orientedImage` or `cropping` is nil) and
  `Redactor.apply` (`unreadablePixels`, `unbuildableImage`): they guard Core Graphics allocation and readback and are
  not reachable from a generated document (`PixelBuffer` falls back to sRGB). Covered by review only: each must throw,
  never return the unburned `image`.
- `Redactor.apply(_:to:from:)` and `RenderCache` (the incremental burn the editor's preview and export use); see
  `IncrementalBurnTests`.
- Vision OCR finding the words (`TextFinder`), auto-hide (`SensitiveText`), the editor's Text/Area flip and `drawn`
  (plan 015), Recent save and reopen geometry (plan 004), `EditorModel` export and Copy, `ExportError`, the share
  extension's pixel budgets, the live preview layers (`MarkLayer`, `LiftedMarkView`), App-side `copyText`.
- Pictures over 240 px, Display P3 or 16-bit sources, canvases big enough to hit `outputBudget`.
- Where `Layout.composition` puts each card (trusted input, see above).

## Does my change touch the covered code?

Rerun the check when the diff touches any of these:

- `ShottKit/Render/Renderer.swift`: `render(_:maxPixel:photos:cache:prunesCache:)`, `burned(_:cache:)`,
  `burned(_:crop:cache:)`, `cropLocalRedactions(_:crop:)`, `local(_:crop:)`, `outputSize(canvas:maxPixel:budget:)`.
- `ShottKit/Render/Layout.swift`: `effectiveCrop(_:)`, `composition(for:)`, `canvas(for:backdrop:)`, `Placement`.
- `ShottKit/Render/Orientation.swift`: `Orientation.image(_:quarters:)`, `normalized`, `size`,
  `ShotImage.orientedSize`, `ShotImage.orientedImage`.
- `ShottKit/Render/BackdropRenderer.swift`: `render(cards:backdrop:canvas:photos:cache:overlay:)`, `drawSubject`.
- `ShottKit/Render/Raster.swift` `scaled`; `ShottKit/Render/MarkRenderer.swift` `marked` (pass-through with no marks).
- `ShottKit/Redact/Redactor.swift`: `apply(_:to:)`, `affectedRegion`, `burn`, `cover`, `lineBars`, `padded`,
  `amount`, `areaBlurRadius`, `regionMargin`.
- `ShottKit/Redact/Blur.swift` `blur`; `Pixelate.swift` `pixelate`, `pixelBlock`, `averageBlocks`; `Erase.swift`
  `erase`, `dominantSurrounding`, `fill`; `Tint.swift` `wash`, `roundCorners`; `PixelBuffer.swift` `init?(_:)`,
  `makeImage`, `composite`, `clamped`, `rotateClockwise`.
- `ShottKit/Document/Models.swift`: `Redaction`, `RedactStyle`, `RedactTarget`, `RedactTint.rgb`, `ShotImage` (`crop`,
  `quarters`, `redactions`, `offset`), `ShotDocument`, `Arrangement`, `Backdrop`, `ImageOffset`.

Quick test: `git diff --stat <sync commit>..HEAD -- ShottKit/Render ShottKit/Redact ShottKit/Document/Models.swift`.

## Run it

There is no Mac here; CI is the compiler. Push your branch (never `main`), then from the repo root:

```
.claude/skills/verify-shott/verify.sh launch <branch> ShottKitTests/RedactionBurnInPropertyTests
```

It prints the run id and runs only this suite (build, then the suite; the unit test step allows 10 minutes). Then
`verify.sh wait <id>` (start it without awaiting it; a sub-agent never waits on CI, it reports the id and stops) and
`verify.sh evidence <id>`. The failure lines are Swift Testing issues, which the evidence summary may miss. The run's
"Test failures" step lists the first line of each (`recorded an issue ... PBT-FAIL ...`); also read:

```
gh run view <id> --log | grep -E 'PBT|RedactionBurnIn'
```

A pass is the suite passing with no `PBT-FAIL` line. Each seed also prints a `PBT seed=... failures=0` summary
(cases, renders, milliseconds, boxes checked per style); it shows only if it lands in the last 120 lines of xcodebuild
output that the step keeps, or in the `TestResults` bundle. The lint job runs too and does not gate the tests; a
swift-format failure there is style, not the check (apply the `swift-format-patch` artifact).

## Read a failure

Each failure is one line:
`PBT-FAIL seed=0x... case=N prop=P1|P2|P3|THROW img=I box=J <style> <target> rect=... strength=... tint=... : <what>`,
then `replay: SHOTT_PBT_SEED=... SHOTT_PBT_CASES=N+1` and `case: ...` (every screenshot's size, format, `quarters`,
crop, offset and boxes, the backdrop, arrangement and `maxPixel`). At most 6 are shown per seed. Coordinates of boxes
are in the screenshot's turned frame; "first at output (x,y)" is a pixel of the rendered PNG.

- **P1 "N of M output pixels inside the box equal the render with no boxes"**: original pixels show where the box should
  be. Usual causes: a box mapped through the wrong crop offset, turn or scale, a style that skips its burn, a box
  dropped by `cropLocalRedactions`.
- **P1 "solid pixels are not its tint"**: the box landed elsewhere, or something drew over it.
- **P2 "new pixels under the box changed K output pixels"**: something of the hidden pixels reaches the output: the
  pixels were turned differently from the boxes, the box burned in the wrong place, or the style reads what it covers.
- **P3 / THROW**: the error type or a throw on a well-formed edit.
- **Generator reach** (`no <style> box reached P1`): the generator stopped producing checkable boxes; fix the generator.

Real bug or oracle error? Check the case by hand against the code: work out where the box should land from the case
line (crop clamp, turn, card `imageRect`, scale). If the code does what `AGENTS.md` promises and the test expected
something else, the oracle is wrong: a band too thin for a new resampling path, a new style or target the oracle does
not know, or layout math the test re-derives incorrectly. Fix the test then, and say why in the commit. If the code
disagrees with `AGENTS.md`, it is a real bug: keep the property, report the case in the code's words, and do not
weaken the check to pass. A failure only on a malformed case is still a leak if it is P1 or P2.

Known finding, predicted from the code when this skill was written (confirm it on the first run, and drop this note if
the anchor passes): **anchor `eraseWholeCrop` fails P2.** When an erase box
covers the whole crop, `Redactor.apply` reads the whole crop into the buffer, `PixelBuffer.erase` finds no ring
(`dominantSurrounding` is nil and `hasRows`/`hasColumns` are false) and falls back to `averageBlocks` over the box,
so the output is the mean color of the hidden pixels, against `RedactStyle.erase`'s "nothing of the covered pixels is
left". A generated case that hits it reads the same way. The leak is one average color, so the harm is small.

## Replay a seed

- CI (`ci.yml` forwards no `SHOTT_PBT_*` variable): on a scratch branch, set `defaultSeeds = [<seed>]` and
  `defaultCases = <case + 1>` in the test file, push, `verify.sh launch <scratch> ShottKitTests/RedactionBurnInPropertyTests`.
- A Mac: `TEST_RUNNER_SHOTT_PBT_SEED=<seed> TEST_RUNNER_SHOTT_PBT_CASES=<case + 1> xcodebuild test ... -only-testing:ShottKitTests/RedactionBurnInPropertyTests`.
  xcodebuild strips `TEST_RUNNER_`, so the test reads `SHOTT_PBT_SEED` (hex with `0x` or decimal) and `SHOTT_PBT_CASES`.
- Widen a run the same way: more cases or other seeds. Case `N` of seed `S` is generated from `S &+ N &* 0x9E3779B97F4A7C15`.

## When the change is intended

If a change alters what burns where on purpose (a new style, target, padding rule, placement), update the oracle in
the test (`Oracle`, `CardMap`, `Generator`) to match the new promise in `AGENTS.md`, run it on the change and on a
scratch break (below), then move the sync record.

Prove the check still bites: on a scratch branch, break the code in one realistic place (for example drop `- crop.y`
in `Renderer.local(_:crop:)`), launch the suite, see P1 or P2 fail, then delete the scratch branch.
That exact break is on `scratch/redaction-break` from when this skill was written.

## Sync record

Last confirmed against commit 7b1013e (base of `test/redaction-burn-in`; the covered product code is unchanged by it).
Confirmed by reading the code; the first CI run of the suite was pending when this was written.

Move this commit forward only after you have confirmed that the test still describes the code at the new commit: the
covered functions above still do what the oracle assumes, and the run passes, or fails only on the findings listed
here.
