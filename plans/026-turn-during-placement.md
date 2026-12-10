# Plan 026: A turn during a box placement puts the box on the pixels it was drawn over

> **Executor instructions**: Follow this plan step by step. Run every verification command and confirm the expected
> result before moving to the next step. If anything in "STOP conditions" happens, stop and report - do not improvise.
>
> **Drift check (run first)**: `git diff --stat e3570d5..HEAD -- App/Editor/EditorModel.swift Tests/ShottKitTests/EditorModelTests.swift`
> If either file changed since this plan was written, compare the "Current state" excerpts against the live code
> before proceeding; on a mismatch, treat it as a STOP condition.

## Status

- **Priority**: P2
- **Effort**: M
- **Risk**: LOW
- **Depends on**: none
- **Category**: bug (privacy)
- **Planned at**: commit `e3570d5`, 2026-12-09

## Why this matters

A text-scope Hide box stores the OCR word boxes it found. Vision runs asynchronously (roughly 100-500 ms).
The user can turn the screenshot while it runs: the Crop tool's Rotate is one tap, and opening it does not
cancel a placement. The word boxes come back in the frame the picture had when Vision started, but the box is
fitted and stored in the frame the picture has now. After a quarter turn the two frames differ, so the stored
box can sit beside the words it was drawn over - and a private word stays readable in the export. The
auto-hide scan already handles the same race (`scanForPrivateDetails` rotates its found boxes by the turn made
meanwhile); box placement does not.

## Current state

- `App/Editor/EditorModel.swift` - the editor model. Relevant members:
  - `redact(_:)` (around line 926): captures `imageID`, awaits `target(for:over:in:)`, then `fitted(rect, to: target, in: imageID)`.
  - `chooseRedactScope(_:)` (around line 994): the same two calls for the picked box.
  - `wordBoxes(in:of:)` (around line 1204):
    ```swift
    private func wordBoxes(in rect: PixelRect, of imageID: UUID) async -> [PixelRect]? {
        pendingSelection = rect
        defer { pendingSelection = nil }
        guard let shot = document.images.first(where: { $0.id == imageID }) else { return nil }
        let cache = renderCache
        let turned = await Task.detached(priority: .userInitiated) { cache.orientedImage(of: shot) }.value
        guard let image = turned else { return nil }
        let boxes = try? await TextFinder.wordBoxes(in: image, rect: rect)
        guard let boxes, !boxes.isEmpty else { return nil }
        return boxes
    }
    ```
  - `fitted(_:to:in:)` (around line 1097) reads `document.images.first(where: { $0.id == imageID })?.orientedSize` - the size
    now, after any turn.
  - `scanForPrivateDetails` (around line 1183) already does the right thing for the auto-hide scan:
    `Orientation.rotateCW(found, in: scanned, quarters: now.quarters - quarters)`.
- `ShottKit/Render/Orientation.swift` - `rotateCW(_ boxes: [PixelRect]...)` does not exist; `rotateCW(_ redactions:in:quarters:)` does.
  `Orientation.rotateCW(_ rect: PixelRect, in size: PixelSize)` is the per-turn primitive.
- Conventions: the repo uses Swift Testing (`@Test`, `#expect`) in `Tests/ShottKitTests/`, 4-space indent,
  swift-format at 120 columns, doc comments in plain English above non-obvious members.
  Existing test pattern for interleaving async work:
  `Tests/ShottKitTests/EditorModelTests.swift` around line 960:
  ```swift
  let scan = Task { await model.hidePrivateDetails() }
  for _ in 0..<100_000 where !model.isScanning { await Task.yield() }
  #expect(model.isScanning)
  model.apply { $0.backdrop = Backdrop() }
  #expect(await model.keepEdits())
  #expect(await scan.value == 1)
  ```
  `model.isPlacing` is the equivalent flag for a box placement.

## Commands you will need

| Purpose | Command | Expected on success |
|---------|---------|---------------------|
| Format lint | `scripts/swift-format.sh lint` (needs Docker) | exit 0 |
| Rules | `scripts/check-rules.sh` | `rules ok` |
| Compile + test | `gh workflow run ci.yml --ref <branch>`, then `scripts/ci-watch.sh <run-id>` | exit 0, every job green |

This machine has no Mac, so Swift is only compiled by CI. Never claim a Swift change passes without a green CI run.

## Scope

**In scope**:
- `App/Editor/EditorModel.swift`
- `Tests/ShottKitTests/EditorModelTests.swift`

**Out of scope**:
- `ShottKit/Render/Orientation.swift` (its rect rotation is already correct and tested).
- `scanForPrivateDetails` and the auto-hide path (already handles the turn; do not restyle it).
- Any other gesture race (undo during placement is already guarded by `placementEpoch`).

## Steps

### Step 1: Return word boxes in the frame the picture has now

In `wordBoxes(in:of:)`, keep the screenshot and its turn from when Vision starts, and rotate the result by
every turn made since, exactly as `scanForPrivateDetails` does:

```swift
guard let shot = document.images.first(where: { $0.id == imageID }) else { return nil }
let quarters = shot.quarters
let scanned = shot.orientedSize
let cache = renderCache
let turned = await Task.detached(priority: .userInitiated) { cache.orientedImage(of: shot) }.value
guard let image = turned else { return nil }
let found = try? await TextFinder.wordBoxes(in: image, rect: rect)
guard let found, !found.isEmpty else { return nil }
// A turn made while Vision read moves the boxes into the frame the picture has now, as the
// private-detail scan does. The screenshot can also be gone.
guard let now = document.images.first(where: { $0.id == imageID }) else { return nil }
return Orientation.rotateCW(found, in: scanned, quarters: now.quarters - quarters)
```

Add a `[PixelRect]` overload of `rotateCW` next to the existing `[Redaction]` one in `Orientation.swift` only if
you prefer it; an inline loop with `Orientation.rotateCW(rect, in:)` is also acceptable, but keep the size
advancing as it does there (`size = PixelSize(width: size.height, height: size.width)` after each turn).
Note `quarters` may be negative after rotating counterclockwise? No: Rotate is clockwise only, so the difference
is 0...3; `rotateCW(_:in:quarters:)` already normalizes.

**Verify**: `git grep -n "quarters: now.quarters - quarters"` shows the scan's line and your new one.

### Step 2: Keep the fit on the current frame

`fitted` already reads the current `orientedSize`, so with step 1 it becomes consistent. Re-read it and add a
short comment saying the boxes are in the current frame. No other change.

**Verify**: `git diff` shows no change to the arithmetic in `fitted`.

### Step 3: Test the turn during a placement

Add to `Tests/ShottKitTests/EditorModelTests.swift` a test named
`aTurnDuringAPlacementKeepsTheBoxOnItsWords`. Build a text fixture (see `Fixtures.text`), draw a box over a known
private word, turn the picture once while `isPlacing`, and assert the new redaction covers the turned word:

```swift
@Test func aTurnDuringAPlacementKeepsTheBoxOnItsWords() async throws {
    let image = Fixtures.text(["Mail jane@example.com"], width: 900, height: 300, fontSize: 72)
    let model = EditorModel(source: SourceImage(image), defaults: try makeDefaults(), recents: makeRecents())
    let before = model.document.activeImage.orientedSize
    let rect = PixelRect(x: 0, y: 0, width: 900, height: 300)
    let place = Task { await model.redact(rect) }
    for _ in 0..<100_000 where !model.isPlacing { await Task.yield() }
    model.rotateClockwise()
    await place.value
    let after = model.document.activeImage.orientedSize
    #expect(after.width == before.height && after.height == before.width)
    let box = try #require(model.document.activeImage.redactions.last)
    #expect(box.rect.cgRect.intersects(after.cgRectForText)) // ...
}
```

The exact assertion for "covers the turned word" is the executor's judgment, but it must be a real geometric
check, not just `#expect(box.rect != .zero)`. A workable one: the union of the box's word boxes, turned back by
one quarter, must overlap the rect the words occupied before the turn (compute it from the fixture's known text
position, or compare against a run of the same code with no turn: the turned box must equal
`Orientation.rotateCW(unturnedBox)`, which is deterministic). Prefer the comparison against the unturned run:
run the same placement twice (once with a turn) and assert the turned box is the unturned box turned.

Make sure the test fails on the current code before the fix (run it in CI on a branch with only the test) and
passes after it.

**Verify**: CI green with the new test; the test's name appears in the CI log.

## Test plan

- New: `aTurnDuringAPlacementKeepsTheBoxOnItsWords` in `EditorModelTests.swift`, covering the regression above.
- Existing pattern: the scan interleave test around `EditorModelTests.swift:960`.
- Verification: CI unit tests green, including the new test.

## Done criteria

- [ ] `wordBoxes` returns boxes turned by any turn made during Vision.
- [ ] New test exists, failed before the fix and passes after it (say which CI runs show each).
- [ ] `scripts/check-rules.sh` prints `rules ok`; swift-format lint is clean.
- [ ] No files outside the in-scope list are modified.
- [ ] `plans/README.md` status row updated.

## STOP conditions

- The excerpts above do not match the live code.
- `Orientation.rotateCW(_:in:quarters:)` cannot express the turn without changing `Orientation.swift`.
- The test cannot be made deterministic (Vision finishes before the turn every run); in that case report it and
  keep the fix with a lower-level test of the rotation step instead.

## Maintenance notes

- Any future async work that writes a box (auto-hide, scope switch, reshape) must think about the turn made
  meanwhile. Auto-hide and this plan handle it; if a new path is added, reuse the same pattern.
- A reviewer should check the test really interleaves (the turn happens while `isPlacing`), not after.
