# Plan 031: One mapping from picture pixels to display points, shared by the overlays

> **Executor instructions**: Follow this plan step by step. Run every verification command. If anything in
> "STOP conditions" happens, stop and report.
>
> **Drift check (run first)**: `git diff --stat e3570d5..HEAD -- App/Editor/StrokeOverlay.swift App/Editor/ArrowOverlay.swift App/Editor/NoteOverlay.swift App/Editor/SelectionOverlay.swift`
> On any change, compare the excerpts below with the live code; on a mismatch, STOP.

## Status

- **Priority**: P3
- **Effort**: M
- **Risk**: MED
- **Depends on**: none
- **Category**: tech-debt
- **Planned at**: commit `e3570d5`, 2026-12-09

## Why this matters

Each touch overlay maps between the screenshot's pixel frame and the displayed image with its own copy of the same
three lines: a `scale` (display points per image pixel), `pixel(_:)` (display point to image pixel, shifting by the
image frame) and `display(_:)` (the inverse). Three copies exist today, and they already differ in small ways (one
takes a `PixelPoint`, one a `CGPoint`), which is how a gesture bug starts: a fix to the reach or the origin in one
overlay does not reach the others. One small value type makes them agree and gives the next overlay a single
place to plug into. This is a pure refactor: no behavior may change.

## Current state

- `App/Editor/StrokeOverlay.swift:315-324`:
  ```swift
  private func pixel(_ point: CGPoint) -> CGPoint {
      let local = CGPoint(x: point.x - imageFrame.minX, y: point.y - imageFrame.minY)
      return SelectionGeometry.pixelPoint(local, displaySize: imageFrame.size, crop: crop)
  }

  private func display(_ point: CGPoint) -> CGPoint {
      CGPoint(
          x: imageFrame.minX + (point.x - CGFloat(crop.x)) * scale,
          y: imageFrame.minY + (point.y - CGFloat(crop.y)) * scale)
  }
  ```
- `App/Editor/ArrowOverlay.swift:192-201`: the same two functions (`display` takes a `PixelPoint`).
- `App/Editor/NoteOverlay.swift:282-291`: the same two functions.
- Each file also has `private var crop: PixelRect { Layout.effectiveCrop(model.document.activeImage) }` and
  `private var scale: CGFloat { imageFrame.width / CGFloat(max(crop.width, 1)) }`.
- `App/Editor/SelectionGeometry.swift` already holds the pure mapping helpers (`pixelPoint`, `displayRect`).
- Conventions: small pure helpers live in ShottKit or in a `Geometry`-style enum in `App/Editor`, documented with a
  plain-English doc comment; views keep their own layout state.

## Commands you will need

| Purpose | Command | Expected on success |
|---------|---------|---------------------|
| Format lint | `scripts/swift-format.sh lint` (Docker) | exit 0 |
| Compile + test | `gh workflow run ci.yml --ref <branch>`, then `scripts/ci-watch.sh <run-id>` | exit 0 |

No Mac: CI is the compiler, and the UI tests (drawing, moving a note, picking an arrow) are the behavior check.

## Scope

**In scope**:
- `App/Editor/StrokeOverlay.swift`
- `App/Editor/ArrowOverlay.swift`
- `App/Editor/NoteOverlay.swift`
- `App/Editor/SelectionGeometry.swift` (the new type may live here instead if it reads better; pick one)
- `Tests/ShottKitTests/SelectionGeometryTests.swift` (tests for the new type)

**Out of scope**:
- `SelectionOverlay.swift` (it maps rects, not points; do not force it into the same type).
- `Canvas.swift`, `EditorModel.swift`, any gesture threshold or behavior.
- `LiftedMarkView.swift` (different space: canvas points, not picture points).

## Steps

### Step 1: Add the type

In `SelectionGeometry.swift` (or a new `App/Editor/ImageMapping.swift` - one file, your call, say which in the commit),
add:

```swift
/// Maps between a screenshot's turned-frame pixels and its place on the displayed image.
struct ImageMapping {
    let imageFrame: CGRect
    let crop: PixelRect

    /// Display points per image pixel.
    var scale: CGFloat { imageFrame.width / CGFloat(max(crop.width, 1)) }

    /// A point of the overlay's space to picture pixels.
    func pixel(_ point: CGPoint) -> CGPoint {
        let local = CGPoint(x: point.x - imageFrame.minX, y: point.y - imageFrame.minY)
        return SelectionGeometry.pixelPoint(local, displaySize: imageFrame.size, crop: crop)
    }

    /// A point of the turned frame to the overlay's space.
    func display(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: imageFrame.minX + (point.x - CGFloat(crop.x)) * scale,
            y: imageFrame.minY + (point.y - CGFloat(crop.y)) * scale)
    }
}
```

**Verify**: the file compiles in CI (step 3).

### Step 2: Adopt it in the three overlays

In each overlay add `private var mapping: ImageMapping { ImageMapping(imageFrame: imageFrame, crop: crop) }`,
replace the local `scale` uses with `mapping.scale` (or keep `scale` as `mapping.scale`), and delete the two local
functions in favor of `mapping.pixel` / `mapping.display`. Where a call passes a `PixelPoint`, pass `.cgPoint` and
keep the same arithmetic. Change no threshold, no offset, no order of operations.

**Verify**: `git grep -n "private func pixel(" App/Editor` prints nothing.

### Step 3: Test the mapping

Add to `SelectionGeometryTests.swift`:

```swift
@Test func aMappingRoundTrips() {
    let mapping = ImageMapping(
        imageFrame: CGRect(x: 30, y: 12, width: 300, height: 200),
        crop: PixelRect(x: 10, y: 20, width: 600, height: 400))
    let point = CGPoint(x: 123.5, y: 77.25)
    let back = mapping.display(mapping.pixel(point))
    #expect(abs(back.x - point.x) < 0.001 && abs(back.y - point.y) < 0.001)
    #expect(abs(mapping.scale - 0.5) < 0.0001)
}
```

**Verify**: CI green.

### Step 4: Full CI

**Verify**: `gh workflow run ci.yml --ref <branch>` then `scripts/ci-watch.sh <run-id>` exits 0 - especially the UI
tests for drawing, arrows and notes.

## Test plan

- New: `aMappingRoundTrips` (exactness of the shared mapping).
- Regression: the existing UI tests (`DrawFlowTests`, `ArrowFlowTests`, `TextFlowTests`) must stay green, since they
  exercise the three overlays' gestures.

## Done criteria

- [ ] `git grep -n "private func pixel(" App/Editor` returns nothing.
- [ ] No behavior change in the diff beyond the extraction (a reviewer compares each removed function with the type).
- [ ] New test passes; CI green.
- [ ] swift-format clean; `scripts/check-rules.sh` prints `rules ok`.
- [ ] Only in-scope files modified; `plans/README.md` row updated.

## STOP conditions

- Two copies differ in more than their parameter type (e.g. one applies a rotation). Then they are not the same
  mapping: report the difference and keep that overlay as it is.
- The UI tests fail after the refactor: revert, report the diff to the manager.

## Maintenance notes

- A new overlay takes `ImageMapping` rather than copying the three lines again.
- If a future overlay needs turn-aware mapping, extend the type once (and test it), not per view.
