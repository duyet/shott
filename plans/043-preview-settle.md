# Plan 043: The preview pixel budget waits until the canvas size settles

> **Executor instructions**: Follow this plan step by step. Do not update `plans/README.md`.
>
> **Drift check**: `git diff --stat bc7cf31..HEAD -- App/Editor/Canvas.swift App/Editor/EditorModel.swift`
> `Canvas.swift` may already contain plan 041. If `openHoldWhileTool` differs from plan 041's excerpt, that is expected. If `updatePreviewResolution` or `previewMaxPixel` differs from the excerpts here, STOP.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: MED
- **Depends on**: plans/041-hold-menu.md (same files; apply 041 first)
- **Category**: perf
- **Planned at**: commit `bc7cf31`, 2026-12-25

## Why this matters

`onChange(of: area)` calls `updatePreviewResolution`, which sets `previewMaxPixel`. That property schedules `Renderer.render` whenever the integer changes. The dock, the tool tray, and the keyboard padding animate the canvas height. On a phone in portrait the long side is the height, so each animation frame is a new budget and a new full render. The picture only needs the budget of the size it settles at.

## Current state

`App/Editor/Canvas.swift`:

```swift
.onChange(of: area) {
    updatePreviewResolution(area)
    keepTypedNoteInView(area: area)
}
```

```swift
private func updatePreviewResolution(_ area: CGSize) {
    let screenPixels = Int((max(area.width, area.height) * displayScale).rounded(.up))
    model.previewMaxPixel = zoom > Self.fullResolutionZoom ? nil : screenPixels
    model.previewGestureMaxPixel = Self.gestureDetail * screenPixels
}
```

`onAppear` also calls `updatePreviewResolution(area)` and must stay immediate.

`EditorModel.previewMaxPixel` didSet schedules a render only when the value changed. `previewGestureMaxPixel` schedules only while `draft != nil`. Do not change `EditorModel`.

`.motion` animates layout. A sleep in the change handler is the debounce. There is no existing debounce helper. `Task.sleep` is already used in this repo (`EditorView` sleeps 2 seconds after auto-hide).

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Rules | `scripts/check-rules.sh` | `rules ok` |
| Format | docker `swift format lint --strict` on `App/Editor/Canvas.swift` | exit 0 |

The docker command is `docker run --rm -e HOME=/tmp -v "$PWD:/src" -w /src swift:6.3 swift format lint --strict App/Editor/Canvas.swift`.

## Scope

**In scope**: `App/Editor/Canvas.swift` only.

**Out of scope**: `EditorModel.swift`, the render loop, `keepTypedNoteInView` (it must still run on every area change), zoom's `onChange` (it must still call `updatePreviewResolution` immediately).

## Git workflow

- Branch: `advisor/043-preview-settle` if 041 is not already on your branch. If you are applying this after 041 on the same branch, commit on that branch.
- Commit: `fix(editor): render the preview once when the canvas size settles`
- Do not push.

## Steps

### Step 1: Debounce only the area-driven budget

Add `@State private var resolutionTask: Task<Void, Never>?`.

Add `schedulePreviewResolution(_ area: CGSize)` that cancels `resolutionTask`, then starts a `Task { @MainActor in ... }` which sleeps 250 milliseconds, returns if cancelled, then calls `updatePreviewResolution(area)`.

In `.onChange(of: area)`, call `schedulePreviewResolution(area)` instead of `updatePreviewResolution(area)`. Keep `keepTypedNoteInView(area: area)` immediate.

Leave `onAppear` and the zoom `onChange` calling `updatePreviewResolution` directly.

Do not change the body of `updatePreviewResolution`.

**Verify**: `scripts/check-rules.sh` → `rules ok`, and format lint exits 0.

## Done criteria

- [ ] `onChange(of: area)` does not call `updatePreviewResolution` directly
- [ ] `onAppear` still calls `updatePreviewResolution` directly
- [ ] The zoom `onChange` still calls `updatePreviewResolution` directly
- [ ] `keepTypedNoteInView` still runs inside `onChange(of: area)`
- [ ] `EditorModel.swift` is not modified by this plan
- [ ] Rules and format lint pass

## STOP conditions

- `previewMaxPixel`'s didSet no longer checks `!= oldValue`.
- The only way you can see to debounce is a `Timer` or a new helper type. Use `Task.sleep` instead, or STOP.
- Format lint fails twice.

## Maintenance notes

250 ms is a little shorter than the dock animation, so a slow animation can still render once near the end and once when it settles. That is accepted. Do not render on every frame to keep the picture sharp during the slide. Resting pixels must match a render at the final size, which they do because the last sleep wins.
