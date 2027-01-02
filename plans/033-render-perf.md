# Plan 027: Render speed and hardware acceleration

Owner's ask (2026-12-09): "improve performance, hardware acceleration".

## Status

- **Category**: perf
- **Branch**: `perf/gpu-render`
- **First pass**: an explicit Metal context, a warm-up, a 1024 px blur source and a kept edge color. CI run
  48303238493 against baseline run 48302520533 showed no win, and one test failed (see "What the first pass
  taught").
- **Second pass** (this file): the two real causes are fixed, and every change is measured old against new in one
  process.
- **Done**: in main (`279f2dc`). The A/B numbers below are from CI run 48323511625. Only the `scan` line was not
  measured; rerun with `gh workflow run ci.yml --ref main -f perf=true` to get it.

There is no Mac and no device here. Every number is from the iOS Simulator on a GitHub runner, in a debug build.
The simulator's Core Image is slow whatever the context (about 500 ms for one 0.5 MP blur, on "Metal" and in
software alike), so a blur number says little about an iPhone. Debug Swift loops are slow too, so a burn-in number
is an upper bound.

## What the first pass taught

| Line | Baseline run | First pass run |
|------|--------------|----------------|
| `photo_backdrop_step_ms` | 459 | 543 |
| `redact_burn_ms` | 392 | 496 |
| `wallpaper_blur_preview_ms` | 51 | 36 |
| `sensitive_scan_ms` (code not touched) | 2717 | 4489 |
| `blur_ci_ms` (one 512 x 1024 blur) | 527 | 590 |
| `blur_layer_draw_ms` | 12.6 | 12.4 |

- Code nobody touched moved by 65% between the two runs. **Two CI runs cannot be compared.** A change is now
  measured against the old way in the same process (`RenderABPerfTests`).
- The blur itself is the cost of a padding step (527 ms of 459 to 543), not the 12 ms draw the blur source saved.
  The first pass sped up the wrong part.
- `aLayerFromTheBlurSourceIsTheLayerFromTheFullPicture` failed at 6 of 255. The old blur repeated the last row
  of the layer past its edge, so a small change in that one row showed along the whole edge. The check was right
  to fail, and the blur source is gone.

## What changed

1. **The blurred backdrop no longer follows the canvas size.** The blur's sigma is a share of the canvas's short
   side. In the picture's own pixels that is a share of the picture's short side that changes only with the shape
   of the canvas. `BackdropRenderer.drawWallpaper` rounds that share to a step (`blurStep`, steps 5% apart),
   blurs the whole picture once for the step (`blurredPicture`), and draws it scaled and cut into each canvas.
   `RenderCache` keeps the last two blurred pictures (one in the share extension), keyed by picture and step.
   A Size, inset, shadow or preview-size step is then a draw. A Size drag crosses a step now and then (the whole
   padding range of an iPhone screenshot over a square photo is about four steps), and each step blurs once.
2. **A heavy blur is made from a smaller copy.** The picture is drawn down so its short side is at most 1024 px,
   then halved while the blur is still 8 or more of the copy's pixels. Blur 0.6 behind a phone screenshot is made
   at 512 px or 256 px on the short side: a quarter to a sixteenth of the pixels to blur and to keep.
3. **A changed box is burned in from the kept shot.** `Redactor.apply(_:to:from:)` takes the shot `RenderCache`
   holds and the boxes it holds. It finds the boxes that differ, adds every box within `regionMargin` of one of
   them, and so on, reads that part of the source again, burns those boxes in order, and puts only their rects
   back. A box reads at most 3 px past what it writes, so every other box has the pixels it had. The result
   equals a whole burn byte for byte: `IncrementalBurnTests` holds that for blur, pixelate, solid and erase, for
   text boxes, boxes over one another, boxes 2 px apart, boxes on the picture's edges, a turned and cropped
   picture, and 60 random changes. Export uses the same cache entry.
4. **Kept from the first pass**: the explicit Metal `CIContext` with no intermediates, `Raster.warmUp` at
   launch, and the edge color kept with the burned shot. Each has an A/B line below. Drop the context or the
   warm-up if its line shows it slower.
5. **Removed from the first pass**: the kept blur source (`RenderCache.blurSource`, `BlurSourceKey`,
   `blurSourcePixels`) and its 2 of 255 test.

## The look of a blurred backdrop

Redactions, cards, shadows and marks keep exact pixels. A blurred photo or wallpaper is decoration and is now
held to a look, in `aBlurredBackdropLooksLikeTheBlurOfEachCanvas`, against the old blur of each canvas
(`LegacyBackdrop`, test target only): the channels differ by at most 1 of 255 on average and 8 of 255 at worst.
Three things move a pixel:

- The blur is rounded to a step, so sigma is off by at most 2.5%. On a full black-to-white edge that is under 2
  of 255.
- A heavy blur is made from a smaller copy and drawn up. At 4 or more pixels of sigma the copy holds everything
  the blur leaves.
- The whole picture is blurred, not the part a canvas shows. **Within three sigma of an edge the look changes by
  design**, and the bound is not held there: the old blur repeated the last row of the part it was given, the new
  one reads the picture past a cut. On the striped fixture this band can differ by tens of 255. It is printed
  (`blur_look_edges_*`). An owner who wants the old edge back needs a blur per canvas shape again.

A light blur is a little sharper than before on a canvas shaped like the picture: the copy keeps up to 1.5 times
the pixels the old layer had. It is never softer. A preview and an export can land one step apart when the
canvas rounds across a step: 5% of sigma.

## A/B, old against new in one process

From the CI run on this branch. Each is the median of the rounds, old and new in turn.

To run them again: `gh workflow run ci.yml --ref main -f perf=true`, then read the "Perf report" step. The everyday
run skips `RenderABPerfTests`, `RenderPipelinePerfTests` and `theScanAgainstCheaperAsks` (they doubled the unit test
step), so without `perf=true` these lines are not printed.

Measured on CI run 48323511625 (2026-12-09), old and new alternately in one process, median of each. The scan comparison did not report; rerun with `gh workflow run ci.yml --ref main -f perf=true`.

| Line | What | old ms | new ms | Held |
|------|------|--------|--------|------|
| `backdrop_step` | a padding step over a blurred 2048 px photo, two preview canvases | 523.74 ms | 6.61 ms | new under 0.8 of old |
| `backdrop_blur` | the first blur of that photo, nothing kept | 699.09 ms | 230.08 ms | printed |
| `redact_move` | one of five boxes moves on a 1179 x 2556 screenshot | 383.54 ms | 4.94 ms | new under 0.8 of old, same bytes |
| `zoomed_box_burn` | the same through `Renderer.burned`, two boxes | 67.73 ms | 7.50 ms | new under 1.2 of old |
| `edge_color` | the edge color of a full-size shot | 5.09 ms | 0.01 ms | new under 0.8 of old |
| `blur_context` | `CIContext()` against `Raster.ciContext`, one 512 x 1024 blur | 620.27 ms | 634.27 ms | printed |
| `scan` | the private-detail scan against two cheaper asks | not measured | not measured | printed |

Other lines to read with them: `blur_look_mean_difference`, `blur_look_max_difference`,
`blur_look_edges_max_difference`, `blur_picture_ms` and `blur_picture_side` (the new blur alone),
`blur_ci_metal_first_ms` against `blur_ci_metal_ms` (what the warm-up saves once),
`photo_backdrop_step_ms` and `zoomed_box_move_ms` (whole renders, comparable only within one run).

## The first Copy of an edit (2027-01-02)

A 1290 x 2796 screenshot is 3.6 MP, 14.4 MB. Reading it once is about half a millisecond of an iPhone's memory
bandwidth, so Copy is held back by the work on a core, not by memory. What run 48323511625 says that work is:

| Step | ms | Needed for the clipboard |
|------|----|--------------------------|
| Save to Recent: the screenshot as a PNG, a 600 px render, a JPEG, the document | not measured | no |
| Render the export over a gradient | 75 | yes |
| Encode the export as a PNG (4.5 MP, stripes) | 58 | yes |

Copy ran the three one after the other, so the first Copy made two full-size PNGs before the clipboard had one. In
the app the save now runs beside the export (`EditorModel.exportAndKeep`), and the editor still waits for it before
it goes Home. The share extension keeps the old order, because iOS can end it during the export. The A/B line is
`first_copy` (`RenderABPerfTests.theFirstCopyOfAnEdit`); no number is claimed here until a perf run prints it.

What is left is Core Graphics (the draw and the shadow) and ImageIO's PNG encoder. A Size step is a 32 ms preview in
the same run, over a 16.7 ms frame: about 10 ms is Core Graphics drawing the screenshot down (`bare_preview_ms`), and
the rest is its clip, layer and shadow. Drawing from a smaller copy gives other pixels (see "What was not done, and
why"). A drag of a box renders nothing (`live_drag_box`).

## The private-detail scan

`TextFinder.sensitiveBoxes` asks Vision for the accurate level, language correction off, language detection on,
text down to 12 px, on the full-size screenshot. Nothing was changed. `theScanAgainstCheaperAsks` times that ask
against two cheaper ones in one process: language detection off, and the screenshot at half size. It prints the
times and whether each finds the same details (`scan_*_same`).

A cheaper ask may replace the app's only when it is faster there and finds the same details, and then only after
it finds the same boxes on the fixtures of `SensitiveTextHidesTests` and `SensitiveTerminalOCRTests`. Language
detection off is a risk on a line that mixes scripts, and half size loses small text, so expect neither to pass.
The simulator runs Vision on the CPU; an iPhone uses the Neural Engine, so the 2.7 s here is not the wait there.

## Memory in the share extension

- One blurred picture is kept there, at most 2.2 MP (about 9 MB) for a light blur and a quarter or a sixteenth
  of that for a heavy one. Before this plan it was one layer of at most 1 MP (4 MB). `RenderCache.removeAll()`
  drops it before a PNG is encoded.
- A burn in part holds the kept shot, the new shot and the part being burned, where a whole burn holds the
  source, the region, a copy of it and the new shot. It is never more.
- This is arithmetic, not a measurement: the simulator has no 120 MB limit.

## Golden renders

No golden hash changes. No golden has a blurred wallpaper or photo, an unblurred one is drawn by the same call as
before, and the first render of a shot is the same whole burn.

## What was not done, and why

- **Blur and pixelate redactions on the GPU.** They are vImage box blurs and block averages whose exact pixels
  the goldens hold. `CIGaussianBlur` and `CIPixellate` give other pixels, and `CIPixellate` samples one pixel
  of each block where Shott averages the block, which hides less.
- **The card shadow, the fill and the cards on the GPU.** `CGContext.setShadow` and Core Graphics resampling set
  the pixels of the goldens, and a canvas-size float texture does not fit the extension.
- **A burned shot patched in place.** A burn in part still copies the whole kept shot once. Patching a bitmap the
  cache owns would save that copy and hold a second full-size buffer whenever a render still shows the old one.
- **A smaller source for previews.** A preview drawn from a downsampled screenshot is not the export scaled down.
- **Peak memory.** Not measured (see above).

## Next, once the numbers are in

- If `backdrop_blur_new_ms` is not under `backdrop_blur_old_ms`, the simulator's blur cost is fixed per call
  and the smaller copy buys only memory. Keep it for the memory.
- If `blur_look_max_difference` is near 8, widen nothing: lower `blurStepRatio` to 1.025 first.
- If `six_preview_ms` is far above `gradient_preview_ms`, the six full-size draws are the cost of a slider drag
  with several screenshots. That needs an owner decision, because any fix changes preview pixels.
- If `png_encode_ms` is larger than the export render, Copy is waiting on the encoder, not the renderer.
