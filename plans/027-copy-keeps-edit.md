# Plan 027: Copy reports when it could not keep the edit in Recent

> **Executor instructions**: Follow this plan step by step. Run every verification command and confirm the expected
> result before moving to the next step. If anything in "STOP conditions" happens, stop and report - do not improvise.
>
> **Drift check (run first)**: `git diff --stat e3570d5..HEAD -- App/Editor/EditorView.swift Tests/ShottKitTests/EditorModelTests.swift`
> On any change, compare the "Current state" excerpts against the live code; on a mismatch, STOP.

## Status

- **Priority**: P3
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: bug (data loss)
- **Planned at**: commit `e3570d5`, 2026-12-09

## Why this matters

Copy puts the PNG on the clipboard and then keeps the edit in Recent before going back to Home. The save's
result is discarded: on a full disk the editable edit is dropped without a word. Back already handles the same
failure (it stays in the editor with "Couldn't keep this edit. Tap back again to leave without it."). Copy should
say the same thing instead of closing silently. The user still has the copied PNG, so the fix should inform and
stay open, not trap the user.

## Current state

- `App/Editor/EditorView.swift`, `copy()` around line 702, the tail:
  ```swift
  let shown = ContinuousClock.now
  await model.saveToRecents()
  let defaults = SharedContainer.defaults
  var staysOpen = EditorModel.copyKeepsEditing(in: defaults)
  ...
  if staysOpen {
      withAnimation(.snappy) { didCopy = false }
  } else {
      finish()
  }
  ```
- `close()` (around line 393) is the Back path that already reports a failed keep with `didFailToKeep`.
- `EditorModel.saveToRecents()` (`App/Editor/EditorModel.swift`, around line 1850) is `@discardableResult` and
  returns `false` when the Recent write failed.
- Conventions: toasts go through `show(Toast(...), for:)`; `failureCount += 1` triggers the error haptic.

## Commands you will need

| Purpose | Command | Expected on success |
|---------|---------|---------------------|
| Compile + test | `gh workflow run ci.yml --ref <branch>`, then `scripts/ci-watch.sh <run-id>` | exit 0 |

No Mac: CI compiles Swift. Never claim success without a green run.

## Scope

**In scope**:
- `App/Editor/EditorView.swift`
- `Tests/ShottKitTests/EditorModelTests.swift`

**Out of scope**:
- The Back path (`close()`, `didFailToKeep`) - it already behaves.
- The save-to-Recents implementation.
- The Photos save path in `copy()`.

## Steps

### Step 1: Check the result

In `copy()` replace `await model.saveToRecents()` with:

```swift
let kept = await model.saveToRecents()
```

and after the `staysOpen` lines add, before the remaining-time wait:

```swift
if !kept {
    // The PNG is on the clipboard, but the edit is not in Recent. Say so and stay open,
    // as Back does, so the user can try again or leave knowingly.
    failureCount += 1
    show(
        Toast(
            message: "Copied, but couldn't keep this edit. Tap back to leave without it.",
            symbol: "exclamationmark.triangle.fill"), for: .seconds(4))
    staysOpen = true
}
```

Keep the existing 1-second "Copied" HUD timing. When `staysOpen`, `didCopy` is already reset by the code below
the wait; do not reset it twice.

**Verify**: `git grep -n "let kept = await model.saveToRecents()" App/Editor/EditorView.swift` prints the line.

### Step 2: Test the model half

Add to `EditorModelTests.swift` a test that a save into an unusable directory reports failure:

```swift
@Test func aFailedRecentSaveIsReported() async throws {
    let unusable = RecentStore(directory: URL(fileURLWithPath: "/dev/null/recents"))
    let model = EditorModel(source: try makeSource(), defaults: try makeDefaults(), recents: unusable)
    model.apply { $0.backdrop = Backdrop() }
    #expect(await model.saveToRecents() == false)
}
```

Check the actual `RecentStore` initializer signature (`init(directory:photos:abandonedAfter:maxBytes:now:)`) and
adjust. If `/dev/null/recents` happens to be creatable on the CI runner (it must not be: `/dev/null` is a file),
choose another unwritable path and say why in a comment.

**Verify**: CI green with the test.

## Test plan

- New: `aFailedRecentSaveIsReported` (model reports failure).
- The view branch (toast + stay open) has no automated test: a full disk cannot be made in a UI test. A reviewer
  checks it by reading the diff; say so in the PR/commit body.

## Done criteria

- [ ] `copy()` no longer discards `saveToRecents()`'s result.
- [ ] A failed save shows a toast and keeps the editor open.
- [ ] CI green, including the new test.
- [ ] `scripts/check-rules.sh` prints `rules ok`; swift-format clean.
- [ ] Only in-scope files modified; `plans/README.md` row updated.

## STOP conditions

- `copy()` has been restructured since this plan (the excerpt does not match).
- `saveToRecents()` can no longer fail (it always returns true) - then the finding is stale and you report that.

## Maintenance notes

- Copy, Save and Back all end an edit; any new exit must decide what to do when the Recent write fails. The rule:
  never drop an edit silently.
