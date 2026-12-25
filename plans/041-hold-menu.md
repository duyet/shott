# Plan 041: A hold while a tool is open hits the right mark and does not also draw

> **Executor instructions**: Follow this plan step by step. Do not update `plans/README.md`.
>
> **Drift check**: `git diff --stat bc7cf31..HEAD -- App/Editor/Canvas.swift App/Editor/EditorModel.swift App/Editor/StrokeOverlay.swift App/Editor/ArrowOverlay.swift App/Editor/NoteOverlay.swift App/Editor/SelectionOverlay.swift`
> On a mismatch with an excerpt, STOP.

## Status

- **Priority**: P1
- **Effort**: M
- **Risk**: LOW
- **Depends on**: none
- **Category**: bug
- **Planned at**: commit `bc7cf31`, 2026-12-25

## Why this matters

TestFlight 0.1.45 opens the hold menu while Backdrop, Draw, Arrow, or Text is open. Three holes shipped with that:

1. `openHoldWhileTool` passes canvas pixels per screen point into `imageReach`, which treats them as image pixels. `Placement.scale` is canvas pixels per image pixel (`ShottKit/Render/Layout.swift`). On a resized screenshot the finger hits the wrong mark. Hide's hold calls `openHoldMenu(atCanvas:)` and the default reach is 0, so only the exact ink counts.
2. `StillHold` does not cancel the tool drag. A finger that opens the menu and then moves also starts a stroke, an arrow, or a note move. The tap paths already ignore `holdMenu`. The drag paths do not.
3. The finger is mapped through `shownComposition` (the preview), then `openHoldMenu` hits `Layout.composition(for: document)` (the edit). Mark overlays already refuse touches while those differ (`layoutIsShown`). The new hold does not.

## Current state

`App/Editor/Canvas.swift` `openHoldWhileTool`:

```swift
private func openHoldWhileTool(at start: CGPoint, area: CGSize, lift: CGFloat) {
    guard holdsDuringTool, model.holdMenu == nil, !model.isEditingText, !isTwoFingerPanning,
        let preview = model.preview
    else { return }
    let fitted = fittedSize(of: preview, in: area)
    let point = canvasPoint(ofScreen: start, fitted: fitted, area: area, lift: lift)
    let pixelsPerPoint =
        Double(shownComposition.size.width) / Double(max(fitted.width, 1)) / Double(max(zoom, 0.0001))
    model.openHoldMenu(atCanvas: point, pixelsPerPoint: pixelsPerPoint)
}
```

`layoutIsShown` is the property just below `shownComposition`. It is true when `previewDocument` is nil or its composition equals the edit's.

`EditorModel.openHoldMenu(atCanvas:pixelsPerPoint:)` feeds `imageReach`, which does `Double(points) * pixelsPerPoint` with `lineReach` (14) or `noteReach` (10). The zero-reach overload is:

```swift
func openHoldMenu(atCanvas canvasPoint: CGPoint, reach: Double = 0) {
    openHoldMenu(atCanvas: canvasPoint, reachOf: { _ in reach })
}
```

`SelectionOverlay.armHold` calls `model.openHoldMenu(atCanvas: point)` after a 500 ms sleep. It has `imageFrame`, `crop` (`Layout.effectiveCrop`), and `zoom`.

`StrokeOverlay.surfaceChanged` starts a stroke once the finger leaves the tap slop. It never reads `holdMenu`. `surfaceEnded` commits `.drawing` via `addStroke` and ignores `.cancelled`.

`ArrowOverlay` drag `onChanged` calls `begin` as soon as the finger leaves the tap slop, and `onEnded` calls `finishArrowGesture()` for `.drawing` and `.reshaping`. The tap branch already checks `holdMenu == nil`.

`NoteOverlay` drag `onChanged` starts `.moving` or `.turning` the same way, and `onEnded` calls `finishTextGesture()` for those phases.

`MarkTouchOverlay` is the reference that already works: `didHold` makes the rest of that drag return, and its `pixelsPerPoint` is `1 / zoom / mapping.scale` (image pixels per screen point).

Conventions: Swift 6, line length 120, comments explain why. Match the comment voice already in these files. `scripts/check-rules.sh` must stay green. There is no local Swift compiler. Do not start CI.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Rules | `scripts/check-rules.sh` | exit 0, prints `rules ok` |
| Format | `docker run --rm -e HOME=/tmp -v "$PWD:/src" -w /src swift:6.3 swift format lint --strict` on each edited Swift file | exit 0 |

## Scope

**In scope**:

- `App/Editor/Canvas.swift`
- `App/Editor/EditorModel.swift`
- `App/Editor/StrokeOverlay.swift`
- `App/Editor/ArrowOverlay.swift`
- `App/Editor/NoteOverlay.swift`
- `App/Editor/SelectionOverlay.swift`
- `Tests/ShottKitTests/OneThumbTests.swift`

**Out of scope**:

- `MarkTouchOverlay.swift` and `imageReach` itself. Callers that already pass image pixels (`activeMarkTouches`, `markTouched`) must keep passing image pixels.
- Docs (plan 045). Preview resolution (plan 043). The extension word scan (plan 044).

## Git workflow

- Branch: `advisor/041-hold-menu`
- One commit: `fix(editor): a hold while a tool is open hits the mark and does not draw`
- Do not push.

## Steps

### Step 1: Reach is image pixels, and a stale layout waits

In `openHoldMenu(atCanvas:pixelsPerPoint:)`, treat `pixelsPerPoint` as canvas pixels per screen point. Convert when each mark is tested, using the active screenshot's `Placement.scale` at that moment (so a hold that activates another screenshot uses the new scale):

```swift
let scale = Layout.composition(for: document).placement(of: document.activeImageID)?.scale ?? 1
Self.imageReach(for: mark, pixelsPerPoint: pixelsPerPoint / max(scale, 0.0001))
```

Do not change `imageReach` or `activeMarkTouches`.

In `openHoldWhileTool`, return immediately unless `layoutIsShown`. Keep passing canvas pixels per screen point (the value already computed). Do not divide by scale at the call site. The model does that.

In `SelectionOverlay.armHold`, stop calling the zero-reach overload. Pass canvas pixels per screen point:

```swift
let imagePerPoint = Double(CGFloat(crop.width) / max(imageFrame.width, 0.0001) / max(zoom, 0.0001))
let scale = Layout.composition(for: model.document).placement(of: model.document.activeImageID)?.scale ?? 1
model.openHoldMenu(atCanvas: point, pixelsPerPoint: imagePerPoint * scale)
```

`imagePerPoint * scale` is canvas pixels per screen point. The model divides by the scale again, including after the active screenshot changes.

**Verify**: `scripts/check-rules.sh` → `rules ok`.

### Step 2: A hold cancels the tool drag

At the top of `StrokeOverlay.surfaceChanged`, `ArrowOverlay`'s drag `onChanged`, and `NoteOverlay`'s drag `onChanged`:

```swift
if model.holdMenu != nil {
    // The hold already opened. The rest of this finger must not draw.
    phase = .cancelled
    return
}
```

For the stroke, also set `live = []` before returning so `surfaceEnded` cannot commit points. `surfaceEnded` already ignores `.cancelled`. Arrow `onEnded` must not call `finishArrowGesture()` for `.cancelled` (it already does not). Note `onEnded` must not call `finishTextGesture()` for `.cancelled` (it already does not).

Do not add a new undo. The hold fires only while the finger is still inside the tap slop, so `phase` is still `.pressing` and `begin` has not run. If you find `begin` has already inserted an arrow before this check can run, STOP.

**Verify**: `scripts/check-rules.sh` → `rules ok`.

### Step 3: A unit test for the scaled reach

In `Tests/ShottKitTests/OneThumbTests.swift`, add one test. Use `makeModel()` as the pattern. Build a second case that does not fit `makeModel` if you need two images: follow `Tests/ShottKitTests/MultiImageEditingTests.swift` for how a second screenshot is added.

Assert both:

- With one screenshot at scale 1, `openHoldMenu(atCanvas:pixelsPerPoint:)` with `pixelsPerPoint` 1 still finds a stroke the finger is 14 image pixels beside, and misses at 16. `lineReach` is 14. A scale of 1 must not change today's reach.
- Hide's old call with the default reach of 0 is no longer what `armHold` does. You cannot call `armHold` from a unit test. Instead assert the model side: `openHoldMenu(atCanvas: point, pixelsPerPoint: 0)` still misses a point that is not on the ink, and `openHoldMenu(atCanvas: point, pixelsPerPoint: 1)` hits 14 image pixels out when scale is 1.

If a two-image fixture is awkward, a single-image scale-1 test plus a comment that the division is `pixelsPerPoint / placement.scale` is not enough. Set `placement` by resizing. Look at `EditorModel` for the function that sets one screenshot's scale (`scale` on the image, applied by `Layout.composition`). If you cannot make `Placement.scale` something other than 1 without a UI harness, STOP and report the API you found. Do not fake the reach by calling `imageReach` yourself. The test must call `openHoldMenu`.

**Verify**: `scripts/check-rules.sh` → `rules ok`. Format lint the edited Swift files with the docker command. There is no local `swift test`. Say so in the report. Do not start CI.

## Done criteria

- [ ] `scripts/check-rules.sh` prints `rules ok`
- [ ] `swift format lint --strict` exits 0 on every edited Swift file
- [ ] `openHoldWhileTool` returns unless `layoutIsShown`
- [ ] `openHoldMenu(atCanvas:pixelsPerPoint:)` divides by `Placement.scale`
- [ ] Stroke, arrow, and note drags set `.cancelled` and return when `holdMenu != nil`
- [ ] `SelectionOverlay.armHold` does not call the zero-reach overload
- [ ] A unit test calls `openHoldMenu` and expects a hit at 14 image pixels when scale is 1
- [ ] No file outside the in-scope list is modified

## STOP conditions

- An excerpt does not match the file.
- The arrow's `begin` inserts the arrow before the hold check can see `holdMenu`.
- You cannot construct a `Placement.scale` other than 1. Report the API. Do not skip the scale-1 test.
- `check-rules.sh` or format lint fails twice.

## Maintenance notes

`pixelsPerPoint` on `openHoldMenu` is canvas pixels per screen point. `pixelsPerPoint` on `activeMarkTouches` and `markTouched` is image pixels per screen point. Do not unify those names in this plan. A reviewer should check a resized second screenshot by hand later. CI cannot pinch.
