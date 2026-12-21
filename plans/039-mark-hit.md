# Plan 039: One mark hit-test matches the ink

> **Executor instructions**: Do not start until plan 038 has committed on `plan/038-editor-leave`. Branch this worktree from that commit, not from `92d7714`. Work only in `/home/duyet/project/shott-039`. Do not edit `/home/duyet/project/shott`. Do not push or merge.
>
> **Drift check**: `git diff --stat plan/038-editor-leave -- ShottKit/Draw/StrokeGeometry.swift App/Editor/EditorModel.swift App/Editor/MarkTouchOverlay.swift`

## Status

- **Priority**: P2
- **Effort**: M
- **Risk**: MED
- **Depends on**: 038 (same `EditorModel.swift`)
- **Category**: correctness
- **Planned at**: commit `92d7714`, 2026-12-20

## Why this matters

`docs/design/draw.md` line 27 says `StrokeGeometry`'s Catmull-Rom path is shared by the renderer, the live preview, and the hit test. The renderer and `MarkTouchShape` use that path (`StrokeRenderer.swift`, `MarkTouchOverlay.swift` lines 14–17). `StrokeGeometry.touches` (lines 83–86) measures distance to the raw points. The eraser (`EditorModel.erase`, around line 1943), the hold menu, and "keep this screenshot active" call that. A drag across the bowed part of a curve can miss, and a press there can switch screenshots.

Arrow hits diverge the same way. The drawn head is `lineWidth * 1.9` (`ArrowGeometry`). `MarkTouchShape` widens to `width * 2 * headHalfWidth` on 24 samples (lines 18–25). `EditorModel.touches` uses shaft half-width plus reach on 24 samples (around line 1933). Notes use `noteReach` of 10 in the touch shape and a hardcoded 14 in `Canvas.swift` (around line 320) instead of `EditorModel.lineReach`.

Picking a mark still works, because the finger shape wins first. The eraser, a hold, and a press on a mark over another screenshot do not.

## Out of scope

- Do not change how a stroke is drawn or smoothed.
- Do not change line widths, colors, or undo.
- One-image documents stay byte-identical. No golden pixel updates.

## Steps

### Step 1: One hit function

Add a function in `ShottKit` that answers whether a point in image pixels hits a stroke, an arrow, or a note, using the drawn Catmull-Rom path for a stroke (grown by half the line width, plus the caller's reach) and the drawn head width for an arrow. The caller converts `lineReach` and `noteReach` into image pixels. Point the eraser, `activeMarkTouches`, the hold menu, and the screenshot-switch test at it. `MarkTouchShape` should use the same width rules so the finger target and the hit agree.

Delete the raw-point distance check and the extra 24-sample shaft copy once nothing calls them. Keep `Arrow.distance` if a test still uses the centerline; do not use it for hits.

### Step 2: Tests

A point on the bow of a Catmull-Rom curve, away from the raw segments, is a hit. A point just outside the grown width is not. An arrow-head point outside the shaft is a hit. A note uses one reach constant, not 10 in one place and 14 in another.

`swift format lint --strict` on the edited files, via the `swift:6.3` image, exits 0.

## Done criteria

- [ ] Eraser, hold, and the cross-screenshot press use the drawn path
- [ ] `MarkTouchShape` uses the same widths
- [ ] The new tests exist and the formatter is clean
- [ ] No render golden changed
- [ ] One commit on `plan/039-mark-hit`

## STOP conditions

- The hit function needs UIKit or a view. It has to stay in `ShottKit` and be callable from a unit test.
- You cannot branch from 038 because that commit does not exist yet. Stop. Do not branch from `main`.

## Worktree

Create `/home/duyet/project/shott-039` from `plan/038-editor-leave` only after that branch has the plan 038 commit.
