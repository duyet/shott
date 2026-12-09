# Plan 027: Render speed and hardware acceleration

Owner's ask (2026-12-09): "improve performance, hardware acceleration".

## Status

- **Category**: perf
- **Branch**: `perf/gpu-render`
- **Baseline run**: CI run 48302520533 on `perf/gpu-render-baseline` (commit `9438136`: the new perf tests on
  `origin/main` at `939dfeb`, no app change).
- **After run**: the CI run on `perf/gpu-render` (id in the commit report).
- **Not done yet**: the new numbers below are marked "run". Nobody had read either run when this file was written,
  because the agent that wrote it does not wait on CI. Copy them from each run's "Perf report" step.

There is no Mac and no device here. Every number is from the iOS Simulator on a GitHub runner, in a debug build.
The simulator's GPU is the runner's virtual one, so a Core Image number says little about an iPhone. Read
`metal_device`, `blur_ci_ms`, `blur_ci_software_ms` and `blur_ci_metal_ms` in the report before trusting a blur
number.

## How to read the numbers

The unit test step prints `perf name=value` lines, and the "Perf report" step lists them. Each is the fastest of
several runs. `RenderPipelinePerfTests` renders one 1179x2556 screenshot through one `RenderCache`, as the editor
does, at a 1600 px preview and at export size:

| Line | What it times |
|------|---------------|
| `bare_*` | no backdrop |
| `gradient_*`, `mesh_*` | the default backdrop (shadow 0.3) with a linear or mesh gradient |
| `shadow_off_*`, `shadow_full_*` | the same with shadow 0 and 1; the difference is the shadow |
| `inset_*` | inset 0.5, which reads the screenshot's edge color |
| `wallpaper_*`, `photo_*` | a 2048 px wallpaper or picked photo, not blurred |
| `wallpaper_blur_*`, `photo_blur_*` | the same at blur 0.6, with the blurred layer already kept |
| `redact_burn_ms`, `redacted_*` | burning five blur and pixelate boxes in, then a render that reuses them |
| `six_*` | six screenshots in a grid |
| `open_decode_ms`, `first_preview_ms` | decoding the PNG, and decode plus the first preview with nothing kept |
| `png_encode_ms` | encoding the export as a PNG (Copy and Share do this after the render) |
| `blur_layer_draw_ms`, `blur_ci_*` | the two parts of one blurred layer: the Core Graphics draw, the Core Image blur |
| `blur_source_ms`, `blur_layer_from_source_ms` | making the blur source once, and the draw from it (after only) |

`RenderPerfTests` has the older lines. `photo_backdrop_step_ms` is a padding step over a blurred photo, which blurs
again on every step.

## Baseline

From CI run 48279837217 (main at `e17c75a`), the lines that existed before this plan:

| Line | ms |
|------|----|
| `preview_ms` (1200 px, mesh) | 22.1 |
| `export_ms` | 84.7 |
| `cached_preview_ms` / `uncached_preview_ms` | 22 / 80 |
| `photo_shadow_step_ms` | 21 |
| `photo_backdrop_step_ms` | 595 |
| `zoomed_box_move_ms` | 137 |
| `sensitive_scan_ms` | 3455 |

New lines, from run 48302520533: **run** (not read yet).

## What the code already did

The pipeline was already lean, and this plan found no wasted work in the common path:

- Sources are decoded once, at a pixel budget, with `CGImageSourceCreateThumbnailAtIndex` and
  `kCGImageSourceShouldCacheImmediately` (`ImageLoader`).
- `RenderCache` keeps the turned picture, the burned-in shot and the last blurred layer.
- Redactions use vImage (vector code on the CPU) and touch only the part of the picture the boxes reach.
- The backdrop blur already ran through one shared `CIContext`, which uses Metal by default.
- A preview at 22 ms and an export at 85 ms leave one clear outlier: 595 ms for a padding step over a blurred photo.

## What changed

1. **One explicit Metal context.** `Raster.ciContext` is now made by `Raster.makeCIContext(device:)` from
   `MTLCreateSystemDefaultDevice()`. It falls back to the software renderer only when there is no Metal device. It
   sets `cacheIntermediates` to false: every blur is of a new picture, so a kept intermediate is never used again
   and only costs memory. The working color space is left as Core Image's own, so no blurred pixel changes.
   `theSoftwareContextBlursLikeTheSharedOne` holds the two renderers to 2 of 255 a channel and prints the
   difference (`blur_gpu_software_max_channel_difference`).
2. **The context is warm before it is needed.** `ShottApp` calls `Raster.warmUp()` off the main thread at launch,
   so the first blurred backdrop (often the remembered one, on the first screenshot) does not also pay for the
   context and its Metal pipeline. `blur_ci_metal_first_ms` against `blur_ci_metal_ms` shows what that is worth.
   The share extension does not warm it, so an edit with no blur never holds a context there.
3. **A blurred layer is drawn from a blur source.** A blurred layer is at most 1024 px on a side, but each new
   canvas (every padding, inset, aspect or layout step) drew the whole 2048 px picture down into it. The picture
   is now drawn down once so its short side is 1024 px (`BackdropRenderer.blurSource`), `RenderCache` keeps that
   copy, and each layer is drawn from it: a quarter of the pixels. A render with no cache does the same, so the
   cache still never changes the picture. `aLayerFromTheBlurSourceIsTheLayerFromTheFullPicture` holds the layer to
   2 of 255 a channel against the old one and prints the difference (`blur_source_max_channel_difference`).
4. **The edge color is read once.** With an inset, every render drew the whole screenshot down to 32 px to read
   the margin's color. `RenderCache` now keeps the color with the burned-in shot (`edgeSamples`). Same pixels.

## Memory in the share extension

- The context keeps no intermediates now, which lowers what a blur leaves behind.
- The blur source adds one bitmap of at most 2.2 MP (about 8 MB; 4 MB for a square picture) while a blurred
  wallpaper or photo is in use. `RenderCache.removeAll()` drops it with the rest before a PNG is encoded.
- Nothing else moved to the GPU, so no canvas-size texture is made. `Renderer.extensionBackdropOutputPixels` and
  the output budgets are untouched.
- This is arithmetic, not a measurement: the simulator has no 120 MB limit.

## Golden renders

No golden hash should change. The cards, shadows, gradients, marks and redactions are drawn by the same code.
Only a blurred wallpaper or photo can differ, by the amount the two new tests print, and no golden has one.

## What was not done, and why

- **Blur and pixelate redactions on the GPU.** Not done. They are vImage box blurs and block averages whose exact
  pixels the "plain" and "marked" goldens hold. `CIGaussianBlur` and `CIPixellate` give different pixels (far
  over 2 of 255), and `CIPixellate` samples one pixel of each block where Shott averages the block, which hides
  less. A burn-in is also kept by `RenderCache`, so it is paid once per change. `redact_burn_ms` says what it costs.
- **The card shadow on the GPU.** Not done. `CGContext.setShadow` sets the pixels of the "marked" and "solid"
  goldens. A Core Image shadow would need tuning against a device to come within 2 of 255, and a canvas-size
  texture in the extension. `shadow_full_export_ms` minus `shadow_off_export_ms` is the most it could save.
- **The fill and the cards on the GPU.** Not done, for the same two reasons: resampling in Core Image differs from
  Core Graphics at high quality by more than 2 of 255 on fine detail, and a canvas-size float texture does not fit
  the extension's budget.
- **A smaller source for previews.** Not done. A preview drawn from a downsampled screenshot is not the export
  scaled down, and the cached and uncached renders would differ.
- **A preview layer that avoids copies.** Not touched. The canvas shows the `CGImage` with SwiftUI's `Image`,
  another agent is working in `App/Editor`, and no number here points at display.
- **Peak memory.** Not measured (see above).

## Next, once the numbers are in

- If `six_preview_ms` is far above `gradient_preview_ms`, the six full-size draws are the cost of a slider drag
  with several screenshots. That needs an owner decision, because any fix changes preview pixels.
- If `wallpaper_preview_ms` is far above `gradient_preview_ms`, the per-render draw of the 2048 px picture is the
  cost. The same decision applies.
- If `png_encode_ms` is larger than the export render, Copy is waiting on the encoder, not the renderer.
- If `shadow_full_export_ms - shadow_off_export_ms` is large, try the GPU shadow with a device at hand.
