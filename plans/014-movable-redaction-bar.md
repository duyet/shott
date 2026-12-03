# Plan 014: The redaction bar can be dragged out of the way, and its placement is tested

> **Executor instructions**: Follow this plan step by step. Run every verification and confirm the expected
> result before the next step. If anything in "STOP conditions" occurs, stop and report. Do not improvise.
> The swarm manager maintains `plans/README.md`; report your result to the manager.
>
> **Drift check (run first)**: `git diff --stat bc7bbed..HEAD -- App/Editor/Canvas.swift App/Editor/SelectionGeometry.swift Tests/ShottKitTests/SelectionGeometryTests.swift UITests/RedactFlowTests.swift`
> If an in-scope file changed since this plan was written, compare the "Current state" excerpts with the live
> code first. A mismatch is a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: plans/013-draw-while-zoomed.md
- **Category**: bug
- **Planned at**: commit `bc7bbed`, 2026-12-04
- **Worker**: W1 (gestures)

## Why this matters

Issue #20 also asks to move the floating toolbar. The CI capture `2-Box-drawn.png` (run 47198674368) shows why:
the inline bar is a card about 220 by 180 points that sits right above or below the box, so it covers the lines
next to the box the user is checking. With the fuller colors open it is about 352 by 330 points and fits neither
above nor below a box in the middle, so it lands on the box itself.

## Current state

`App/Editor/Canvas.swift:163-172` places the bar; it is private view code with no test:

```swift
private func barCenter(for box: CGRect, area: CGSize) -> CGPoint {
    let gap: CGFloat = 12, edge: CGFloat = 8
    let half = CGSize(width: barSize.width / 2, height: barSize.height / 2)
    var y = box.minY - gap - half.height
    if y - half.height < edge { y = box.maxY + gap + half.height }
    y = min(max(y, half.height + edge), area.height - half.height - edge)
    let x = min(max(box.midX, half.width + edge), max(area.width - half.width - edge, half.width + edge))
    return CGPoint(x: x, y: y)
}
```

`barSize` starts as a guess (`Canvas.swift:35`, 340 by 50) until `onGeometryChange` measures it.
`RedactionBar` lives in `App/Editor/RedactControls.swift:227-267` (owned by another worker; do not edit it).
Design rules (`AGENTS.md`): floating controls are solid cards (`floatingCard` in `App/Design/Theme.swift`) or ink
capsules, never Liquid Glass; colors come from `Theme`; touch targets are `Theme.target` (44 points).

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

**In scope**: `App/Editor/Canvas.swift`, `App/Editor/SelectionGeometry.swift`, `Tests/ShottKitTests/SelectionGeometryTests.swift`, `UITests/RedactFlowTests.swift`.

**Out of scope**: `App/Editor/RedactControls.swift` (the bar's contents), saving the bar position between launches.

## Git workflow

- The swarm works on `main` in the shared checkout. Touch only your in-scope files. Take the git lock the manager names (`flock`) around every git command.
- Semantic commits, simple English. Example from this repo: `fix(backdrop): build the swatch row before the scroll reader`.
- Do not push, tag or release unless the manager told you to. Never force-push `main`. No PRs.

## Steps

### Step 1: Move the placement into SelectionGeometry

Add `static func barCenter(box: CGRect, bar: CGSize, area: CGSize, offset: CGSize = .zero) -> CGPoint` to
`SelectionGeometry` with the math above, plus two changes: when the bar fits neither above nor below, put it on
the side of the box with more room (above or below, clamped) as today; then add `offset` and clamp the result so
the whole bar stays inside `area` with the 8 point edge. `Canvas.barCenter` becomes a call to it.

Tests: a box in the middle (bar above), a box at the top edge (bar below), a box taller than the area (bar
clamped inside), an offset that would leave the area (clamped), a bar wider than the area (centered, no crash).

### Step 2: A grab handle

In `Canvas.swift` add `@State private var barOffset: CGSize = .zero` and `@State private var barOffsetAtDragStart: CGSize?`.
Above the bar, in the same overlay from plan 013 step 5, draw a small handle: an ink capsule 36 by 5 points at
`Theme.ink.opacity(0.35)` inside a 44 by 24 point hit area, centered on the bar's top edge (position it from the
bar center and `barSize.height`). Give it a `DragGesture(minimumDistance: 2)` that sets
`barOffset = start + translation`. Reset `barOffset` to zero in `.onChange(of: model.selectedRedactionID)`.
Accessibility: `.accessibilityLabel("Move controls")`, `.accessibilityIdentifier("redact.bar.handle")`, and
`.accessibilityAction(named: "Reset position") { barOffset = .zero }`.

### Step 3: UI test

Add `testTheBarMovesOutOfTheWay` to `UITests/RedactFlowTests.swift`: draw a box, record `redact.scope`'s frame,
drag `redact.bar.handle` down by 120 points, assert the frame's `minY` grew by at least 60, and attach a
screenshot "Bar moved".

**Verify**: one CI run green with the new unit and UI tests; the "Bar moved" capture shows the bar away from the box.

## Test plan

Five `barCenter` unit cases and one UI test, as listed.

## Done criteria

- [ ] `grep -n "func barCenter" App/Editor/SelectionGeometry.swift` matches
- [ ] CI green with the new tests
- [ ] `scripts/check-rules.sh` prints `rules ok`
- [ ] Only in-scope files changed

## STOP conditions

- The code at the locations in "Current state" does not match the excerpts.
- A verification fails twice after a reasonable fix attempt.
- The fix needs a file outside the in-scope list (another worker owns it). Report the exact change you need.
- Plan 013 step 5 has not landed (the bar is still inside the gestured ZStack). Do 013 first.
- The handle's drag also moves or draws on the image. Then the overlay order is wrong; report it.

## Maintenance notes

- The offset is per picked box and is not saved. If the owner wants it remembered, that is a new setting in `SharedContainer.defaults`.
- W5 adds one sentence to `AGENTS.md` after this lands: the bar has a handle and can be dragged.
