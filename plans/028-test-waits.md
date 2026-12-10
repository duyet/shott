# Plan 028: Preview tests wait on the render, not on fixed sleeps

> **Executor instructions**: Follow this plan step by step. Run every verification command and confirm the expected
> result before moving to the next step. If anything in "STOP conditions" happens, stop and report.
>
> **Drift check (run first)**: `git diff --stat e3570d5..HEAD -- Tests/ShottKitTests/EditorModelTests.swift App/Editor/EditorModel.swift`
> On any change, compare the excerpts below with the live code; on a mismatch, STOP.

## Status

- **Priority**: P3
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: tests
- **Planned at**: commit `e3570d5`, 2026-12-09

## Why this matters

`previewAspect(of:matches:)` and `previewLongSide(of:is:)` in `EditorModelTests` start with a fixed 300 ms sleep,
then poll every 25 ms up to 200 times. Each call therefore costs at least 300 ms and can burn 5 seconds, and under
a loaded CI runner the fixed sleep can expire before the render it waits for even starts, turning into a flaky
failure. The model already exposes `renderIdle()`, which awaits the actual render and layer tasks - the same
primitive other tests use. Waiting on it is both faster and deterministic.

## Current state

- `Tests/ShottKitTests/EditorModelTests.swift`, end of file:
  ```swift
  private func previewLongSide(of model: EditorModel, is length: Int) async -> Bool {
      try? await Task.sleep(for: .milliseconds(300))
      for _ in 0..<200 {
          if let preview = model.preview, max(preview.width, preview.height) == length { return true }
          try? await Task.sleep(for: .milliseconds(25))
      }
      return false
  }

  private func previewAspect(of model: EditorModel, matches aspect: Double) async -> Bool {
      try? await Task.sleep(for: .milliseconds(300))
      for _ in 0..<200 {
          if let preview = model.preview, abs(Double(preview.width) / Double(preview.height) - aspect) < 0.01 {
              return true
          }
          try? await Task.sleep(for: .milliseconds(25))
      }
      return false
  }
  ```
- `App/Editor/EditorModel.swift` around line 2090: `func renderIdle() async { while let task = renderTask ?? layerTask { await task.value } }`.
- Conventions: Swift Testing, helper functions at the bottom of the test file.

## Commands you will need

| Purpose | Command | Expected on success |
|---------|---------|---------------------|
| Compile + test | `gh workflow run ci.yml --ref <branch>`, then `scripts/ci-watch.sh <run-id>` | exit 0, unit tests green |

## Scope

**In scope**:
- `Tests/ShottKitTests/EditorModelTests.swift`

**Out of scope**:
- `EditorModel.swift` (do not change production code for a test-speed fix).
- Any other test file.

## Steps

### Step 1: Wait on the render

Replace the bodies of both helpers with:

```swift
private func previewLongSide(of model: EditorModel, is length: Int) async -> Bool {
    await model.renderIdle()
    guard let preview = model.preview else { return false }
    return max(preview.width, preview.height) == length
}

private func previewAspect(of model: EditorModel, matches aspect: Double) async -> Bool {
    await model.renderIdle()
    guard let preview = model.preview else { return false }
    return abs(Double(preview.width) / Double(preview.height) - aspect) < 0.01
}
```

If the call sites change a setting that starts a render *after* the helper is entered (read each call site: they
set values, then call the helper), `renderIdle` already sees the scheduled task because `scheduleRender()` runs
synchronously in the property's `didSet`. If a call site cannot work this way, keep a bounded poll for that one
and say why in a comment.

**Verify**: `git grep -n "Task.sleep" Tests/ShottKitTests/EditorModelTests.swift` leaves only the deliberate
50/500 ms wait in `theCopiedBarLeavesByItself` (see step 2).

### Step 2: Make the copied-bar wait bounded

`theCopiedBarLeavesByItself` sets `recognizedLifetime = .milliseconds(50)` and sleeps 500 ms. Replace the sleep
with a bounded poll so a slow runner does not flake:

```swift
for _ in 0..<80 where model.recognized != nil { try? await Task.sleep(for: .milliseconds(25)) }
#expect(model.recognized == nil)
```

**Verify**: CI green.

## Test plan

- No new tests: this changes how existing tests wait.
- Verification: CI unit tests green, and the run's wall time is no worse than before (the unit job's log prints
  per-suite times; compare loosely, do not gate on it).

## Done criteria

- [ ] No fixed 300 ms sleeps remain in the two preview helpers.
- [ ] CI unit tests green.
- [ ] swift-format clean; `scripts/check-rules.sh` prints `rules ok`.
- [ ] Only the in-scope file is modified; `plans/README.md` row updated.

## STOP conditions

- A call site relies on the preview changing *some time later* without a scheduled render (e.g. a detached task
  that sets `preview`), so `renderIdle` returns too early. Then keep the poll but drop only the initial fixed
  sleep, and report why.
- The helpers are used to assert that the preview did NOT change - a wait would hide that. Check each call site.

## Maintenance notes

- Tests that wait on UI model state should use `renderIdle()` or a bounded poll; a fixed sleep is a flake waiting
  for a slow runner.
