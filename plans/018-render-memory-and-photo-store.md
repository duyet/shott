# Plan 018: The share extension renders inside its memory budget, a blurred photo backdrop costs one megapixel, and picked photos can be cleared

> **Executor instructions**: Follow this plan step by step. Run every verification and confirm the expected
> result before the next step. If anything in "STOP conditions" occurs, stop and report. Do not improvise.
> The swarm manager maintains `plans/README.md`; report your result to the manager.
>
> **Drift check (run first)**: `git diff --stat bc7bbed..HEAD -- ShottKit/Render/Renderer.swift ShottKit/Render/BackdropRenderer.swift ShottKit/Presets/PhotoBackdropStore.swift ShottKit/Recents/RecentStore.swift ShottKit/Export/Exporter.swift Tests/ShottKitTests`
> If an in-scope file changed since this plan was written, compare the "Current state" excerpts with the live
> code first. A mismatch is a STOP condition.

## Status

- **Priority**: P1
- **Effort**: M
- **Risk**: MED
- **Depends on**: none
- **Category**: perf
- **Planned at**: commit `bc7bbed`, 2026-12-04
- **Worker**: W3 (kit)

## Why this matters

Since v0.1.13 every new screenshot opens with the last backdrop, in the share extension too. iOS ends an
extension at about 120 MB. Copy there renders at full size with a 48 MP output cap made for the app, and a
blurred wallpaper allocates two more canvas-size images. By arithmetic (not measured on a device) a plain
1179x2556 screenshot under a remembered square, blurred wallpaper needs about 150 MB. A crash on Copy in "Edit in
Shott" leaves no trace. Separately, a photo the user picked as a backdrop can never be deleted: the store has no
remove call, and that blocks plan 019's "Clear" fix.

## Current state

`ShottKit/Render/Renderer.swift:43-46`:

```swift
/// The most pixels one render makes, about 190 MB of bitmap. ...
static let maxOutputPixels = 48_000_000
```

`outputSize(canvas:maxPixel:)` (`:50-62`) scales down to it. `App/Editor/EditorModel.swift:439` exports with
`Renderer.render(document, cache: cache)` and no `maxPixel`. `ShottKit/Import/ImageLoader.swift:59` already gives
the extension its own input budget (`extensionPixelCount = 6_000_000`), and `ShottKit/Shared/SharedContainer.swift:25`
has `static let isExtension`.

`ShottKit/Render/BackdropRenderer.swift:92-108`:

```swift
let sigma = Layout.clamp(blur, 0, 1) * wallpaperBlurFraction * Double(min(bounds.width, bounds.height))
guard sigma > 0.3 else {
    ctx.draw(wallpaper, in: rect)
    return
}
let layer = try Raster.makeContext(width: Int(bounds.width), height: Int(bounds.height))
layer.draw(wallpaper, in: rect)
ctx.draw(Raster.blurred(try Raster.finish(layer), sigma: sigma), in: bounds)
```

The layer and the Core Image result are both canvas size.

`ShottKit/Presets/PhotoBackdropStore.swift` (165 lines) has `add`, `restore`, `list`, `hasPhoto`, `image` and no
delete. Writes go through `writeLocked` under `withFolderLock` (`:116-155`), and the decoded cache is a `Mutex<Cache>`
with `forget(except:)` (`:38-40`). It encodes with `RecentStore.jpegData` (`:56`, `:107`), a helper that lives in the
wrong module: `ShottKit/Recents/RecentStore.swift:263-287` `static func jpegData(_ image: CGImage) throws -> Data`,
while `ShottKit/Export/Exporter.swift` holds only `pngData`.

Rule (`AGENTS.md`): "`Renderer.render(_:maxPixel:)` is the only pipeline. Preview and export both call it, so they cannot drift."

## Commands you will need

There is no Mac and no local Swift compiler. GitHub Actions is the compiler. Do not try `swift build`.

| Purpose | Command | Expected on success |
|---|---|---|
| Rule check | `scripts/check-rules.sh` | prints `rules ok` |
| Compile, unit and UI tests | `gh workflow run ci.yml --ref <ref>`, then `scripts/ci-watch.sh <run-id>` | exit 0 (every job green) |
| Read failed assertions | `gh run view <run-id> --log | grep -n "error:"` | the failing lines |
| Style | CI runs `swift-format`; on failure apply `swift-format.patch` from the run's artifact | CI lint job green |

macOS runners are scarce. Batch your steps into one CI run. Ask the manager before dispatching more than two runs.

## Scope

**In scope**:
- `ShottKit/Render/Renderer.swift`, `ShottKit/Render/BackdropRenderer.swift`
- `ShottKit/Presets/PhotoBackdropStore.swift`, `ShottKit/Recents/RecentStore.swift`, `ShottKit/Export/Exporter.swift`
- `Tests/ShottKitTests/RenderLimitTests.swift`, `PhotoBackdropStoreTests.swift`, `ExporterTests.swift`, `RecentStoreTests.swift`
- `Tests/ShottKitTests/RenderExportTests.swift` (create)

**Out of scope**: `App/` (W2 and W4 own the callers), `ShottKit/Redact/`, the `flock` in `withFolderLock`, file protection classes (owner decision, see README).

## Git workflow

- The swarm works on `main` in the shared checkout. Touch only your in-scope files. Take the git lock the manager names (`flock`) around every git command.
- Semantic commits, simple English. Example from this repo: `fix(backdrop): build the swatch row before the scroll reader`.
- Do not push, tag or release unless the manager told you to. Never force-push `main`. No PRs.

## Steps

### Step 1: An output budget per process

In `Renderer` replace the constant with:

```swift
static let appOutputPixels = 48_000_000
/// "Edit in Shott" is ended by iOS at about 120 MB, so its renders stay near 48 MB of bitmap.
static let extensionOutputPixels = 12_000_000
static var maxOutputPixels: Int { SharedContainer.isExtension ? extensionOutputPixels : appOutputPixels }
```

Give `outputSize` a last parameter `budget: Int = maxOutputPixels` and use it in place of `maxOutputPixels` inside.
Add a `RenderLimitTests` case: a 5442x5442 canvas with `budget: Renderer.extensionOutputPixels` comes out at or under 12 MP with the same shape.

### Step 2: Blur a small copy of the wallpaper

In `drawWallpaper`, when `sigma > 0.3`: let `scale = min(1, 1024 / max(bounds.width, bounds.height))`. Make the
layer `bounds.size * scale` (at least 1 pixel a side), draw the wallpaper into `rect` scaled by `scale`, blur with
`sigma * scale`, and draw the result into `bounds`. Above 1024 pixels this changes blurred backdrop pixels a
little; preview and export still share the code, so they match.

### Step 3: JPEG encoding moves to the exporter

Move `jpegData` from `RecentStore` to `Exporter` unchanged, throwing `ExporterError.noDestination` and
`.encodingFailed` in place of `RecentStoreError.encodingFailed`. Update every caller:
`grep -rn "jpegData" ShottKit App ShottAction Tests`. If a caller is outside `ShottKit/` or `Tests/`, STOP.

### Step 4: Photos can be removed

Add to `PhotoBackdropStore`:

```swift
/// Deletes every picked photo and the index. Documents that name one draw the default gradient, like any missing photo.
func removeAll() throws {
    try cache.withLock { entries in
        entries.forget(except: [])
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        try withFolderLock {
            for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
                try FileManager.default.removeItem(at: url)
            }
        }
    }
}
```

Test in `PhotoBackdropStoreTests.swift`: add two photos, `removeAll()`, then `list()` is empty, `image(id:)` is nil
for both, and the folder holds no `.jpg`. A second `removeAll()` on the empty folder does not throw.

### Step 5: One end-to-end proof that an export hides

Create `Tests/ShottKitTests/RenderExportTests.swift`. Use the text fixture and OCR helper that
`Tests/ShottKitTests/OCRTests.swift:76-107` uses. Build a document with `quarters = 1`, a crop, a backdrop and a
text-target blur at strength 0 over one word; call `Renderer.render(document, maxPixel: 1200)`; assert Vision no
longer finds that word and still finds another word. Add one case with a Display P3 source image (`CGColorSpace.displayP3`)
and an area box smaller than the image: the output keeps the P3 color space and a pixel outside the box is unchanged.

**Verify**: one CI run green with the new tests. In the `ui-screenshots` artifact, "Image backdrops" still shows a blurred wallpaper that looks smooth.

## Done criteria

- [ ] `grep -rn "RecentStore.jpegData" ShottKit App ShottAction Tests` returns nothing
- [ ] `grep -n "func removeAll" ShottKit/Presets/PhotoBackdropStore.swift` matches
- [ ] `grep -n "extensionOutputPixels" ShottKit/Render/Renderer.swift` matches
- [ ] CI green
- [ ] Only in-scope files changed

## STOP conditions

- The code at the locations in "Current state" does not match the excerpts.
- A verification fails twice after a reasonable fix attempt.
- The fix needs a file outside the in-scope list (another worker owns it). Report the exact change you need.
- A `BackdropTests` or `WallpaperTests` case compares blurred pixels exactly and fails after step 2. Report the test; do not delete it.
- `RenderLimitTests` or app code reads `maxOutputPixels` in a way a computed property breaks.

## Maintenance notes

- The 12 MP figure is arithmetic. Round 2 item X19 (measure on a device) is still open and needs the owner.
- Plan 019 calls `removeAll()` from Settings. Tell the manager when step 4 is on `main`.
- Known and left alone: a quarter turn re-pads word boxes by their new height (`ShottKit/Redact/Redactor.swift:171-174`), so a turned text box hides more than before. It never hides less.
