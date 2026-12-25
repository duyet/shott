# Plan 044: The share sheet skips the word scan when memory is low

> **Executor instructions**: Follow this plan step by step. Do not update `plans/README.md`.
>
> **Drift check**: `git diff --stat bc7cf31..HEAD -- App/Editor/EditorModel.swift App/Editor/EditorView.swift`
> Plan 041 may have edited `EditorModel.swift`. If `isMemoryLow` or `scanJoined` differs from the excerpts, STOP. Other edits in that file are expected.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: plans/041-hold-menu.md (same file; apply 041 first)
- **Category**: bug
- **Planned at**: commit `bc7cf31`, 2026-12-25

## Why this matters

The share extension is ended by iOS at about 120 MB. Opening an edit skips the word scan when `os_proc_available_memory()` is under 50 MB. Adding a screenshot later goes through `scanJoined`, which skips auto-hide in that case but still calls `readWords`. That is the same Vision pass. Both paths should use one predicate, and the predicate should be testable without being in an extension.

## Current state

`EditorModel`:

```swift
static let lowMemoryBytes = 50 * 1_048_576

static var isMemoryLow: Bool {
    guard SharedContainer.isExtension else { return false }
    let available = os_proc_available_memory()
    return available > 0 && available < lowMemoryBytes
}

static func shouldAutoHide(in defaults: UserDefaults) -> Bool {
    autoHides(in: defaults) && !isMemoryLow
}
```

`scanJoined`:

```swift
if Self.shouldAutoHide(in: defaults) { await hidePrivateDetails(inEach: ids) }
await readWords(in: ids)
```

`EditorView`'s open task skips `readWords()` when `EditorModel.isMemoryLow` is true. It also skips `hidePrivateDetails` in that case, after checking `autoHides`. Leave `EditorView` as it is. It already agrees with the predicate once `isMemoryLow` stays the same.

`os_proc_available_memory()` returns `UInt64`. A test process is not an extension (`SharedContainerTests` asserts that), so a test cannot reach the true branch through the property alone.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Rules | `scripts/check-rules.sh` | `rules ok` |
| Format | docker swift format lint --strict on the two Swift files | exit 0 |

## Scope

**In scope**:

- `App/Editor/EditorModel.swift`
- `Tests/ShottKitTests/OneThumbTests.swift` or `Tests/ShottKitTests/SharedContainerTests.swift` (one new test, in whichever file already imports `Shott` and uses `@Test`)

**Out of scope**: `EditorView.swift`, `Renderer.outputBudget`, auto-hide patterns, plan 041's hold changes (do not revert them).

## Git workflow

- Same branch as 041 if you are stacking. Commit: `fix(editor): skip the word scan in the share sheet when memory is low`
- Do not push.

## Steps

### Step 1: One predicate

Add a pure function next to `isMemoryLow`:

```swift
static func memoryIsLow(availableBytes: UInt64, inExtension: Bool) -> Bool {
    inExtension && availableBytes > 0 && availableBytes < UInt64(lowMemoryBytes)
}
```

Implement `isMemoryLow` as `memoryIsLow(availableBytes: os_proc_available_memory(), inExtension: SharedContainer.isExtension)`.

In `scanJoined`, call `readWords` only when `!Self.isMemoryLow`. Keep the `shouldAutoHide` check for `hidePrivateDetails`.

**Verify**: `scripts/check-rules.sh` → `rules ok`.

### Step 2: Test the predicate

Add one `@Test` that does not touch the filesystem:

- `memoryIsLow(availableBytes: 0, inExtension: true)` is false (iOS reporting none is not low).
- One byte under `lowMemoryBytes`, in an extension, is true.
- Exactly `lowMemoryBytes`, in an extension, is false.
- One byte under `lowMemoryBytes`, not in an extension, is false.

`lowMemoryBytes` is `Int`. Pass `UInt64(EditorModel.lowMemoryBytes)`.

**Verify**: rules ok, and format lint exits 0. Do not start CI.

## Done criteria

- [ ] `isMemoryLow` is one line calling `memoryIsLow`
- [ ] `scanJoined` does not call `readWords` when `isMemoryLow` is true
- [ ] `EditorView.swift` is unchanged
- [ ] The four assertions exist and rules plus format lint pass

## STOP conditions

- `scanJoined` does not look like the excerpt.
- `os_proc_available_memory()` is not a `UInt64`. Adapt the parameter type to whatever it returns and say so. Do not trap.
- The test file you picked does not import the module that declares `EditorModel`. STOP and name the file you tried.

## Maintenance notes

`outputBudget` (8_000_000 pixels for an extension backdrop) is a different gate. Do not fold it into `memoryIsLow`.
