# Plan 002: Copy, Save, Share and Recent wait for a box that is still being placed

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- App/Editor/EditorModel.swift App/Editor/EditorView.swift App/Editor/SelectionOverlay.swift Tests/ShottKitTests/EditorModelTests.swift`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: bug (privacy)
- **Planned at**: commit `69949d2` (main, after round 2 and the Home top card landed), 2026-12-03

## Why this matters

Shott is a screenshot redaction app: an export that leaves out a box the user just drew is the worst bug it can have. New boxes hide text by default, so drawing a box first runs Vision to find the words, and only then adds the box. That takes about 0.2 to 1 second. During that time:

- **Copy and Save** call `EditorModel.exportPNG()`, which waits for the auto-hide scan but not for the box. A Copy right after drawing exports the image without the box.
- **Share** builds its file from `model.document` when the menu opens, and is disabled only while the auto-hide scan runs.
- **Moving a text box** changes its outline during the drag, but its word boxes (what actually gets hidden) stay at the old spot until `finishReshape` re-reads the words. Copy in that window exports the old spot hidden and the new spot visible. A still press during a small move (under 12 points) ends the move with `endGesture()` and never re-reads the words at all.
- **Recent** (`saveToRecents`, called by Back, Copy, the app going to the background and the stack switch) waits for neither the scan nor the box. If the user edits something and leaves while the scan runs, Recent keeps the edit without the auto-hidden boxes, and a reopened Recent is never scanned again.

After this plan every export and every Recent save waits for all pending box work, and Share is unavailable while a box is being placed.

## Current state

Line numbers are from `main` at `69949d2`.

- `App/Editor/EditorModel.swift` — the editor model (`@Observable @MainActor final class EditorModel`).
  - `:176` `@ObservationIgnored private var scan: Task<Int, Never>?` — the in-flight auto-hide scan.
  - `:185` `@ObservationIgnored private var saving: Task<Bool, Never>?` — the save chain (exemplar for this plan's pattern, see below).
  - `:158` `private(set) var pendingSelection: PixelRect?` — set while Vision reads a box's area; the canvas shows a spinner there.
  - `:404-414`:
    ```swift
    func exportPNG() async throws -> Data {
        if let scan { _ = await scan.value }
        endGesture()
        let document = document
        let cache = renderCache
        let png = await Task.detached(priority: .userInitiated) {
            try? Exporter.pngData(Renderer.render(document, cache: cache))
        }.value
        guard let png else { throw ExportError.redactionFailed }
        return png
    }
    ```
  - `:424-432` `func redact(_ rect: PixelRect) async` — `let target = await target(for: redactScope, over: rect)` then `apply { $0.redactions.append(redaction) }`.
  - `:472-482` `func chooseRedactScope(_ scope: RedactScope) async` — awaits `target(for:over:)` then `update(selected.id)`.
  - `:501-511`:
    ```swift
    func finishReshape() async {
        if let selected = selectedRedaction, case .text = selected.target, draft != nil {
            let target = await target(for: .text, over: selected.rect)
            let rect = fitted(selected.rect, to: target)
            update(selected.id) {
                $0.target = target
                $0.rect = rect
            }
        }
        endGesture()
    }
    ```
  - `:675-697` — `saveToRecents()` chains on `saving` and calls `writeToRecents()`, which reads `document` and calls `recents.save`. Neither waits for `scan`:
    ```swift
    func saveToRecents() async -> Bool {
        endGesture()
        let earlier = saving
        let task = Task<Bool, Never> {
            _ = await earlier?.value
            return await writeToRecents()
        }
        saving = task
        return await task.value
    }
    ```
- `App/Editor/EditorView.swift`:
  - `:259-267` Share is built from the document at menu time and disabled only during the scan:
    ```swift
            let shot = ShotPNG(document: model.document) { [model] in model.trackExport(.share) }
            ShareLink(item: shot, preview: sharePreview) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            .disabled(model.isScanning)
    ```
  - `:436` `private func copy()` and `:485` `private func save()` start a `Task` that calls `model.exportPNG()`, then later `model.trackExport`, `model.saveToRecents()` and `finish()`. `model` is `@State`; the stack button (`:168`) can swap it (`switchTo`, `:226`) while that task waits, so the later calls can hit the *new* edit.
- `App/Editor/SelectionOverlay.swift`:
  - `:83-97` `armHold(at:)` — after a 500 ms still press: `if reshaping { model.endGesture() }` then `await model.copyText(at: point)`. When it fires during a move, `onEnded` (`:210-218`) returns early and `finishReshape` is never called.
  - `:224` `Task { await model.finishReshape() }` and `:237-243` `Task { ... await model.redact(rect) }` — both start box work from the gesture's end.
- Tests: `Tests/ShottKitTests/EditorModelTests.swift` (Swift Testing, `@MainActor struct EditorModelTests`). Exemplars to copy:
  - `aTurnDuringTheScanStillHidesTheDetail` (`:450-467`) — starts work in a `Task`, then `for _ in 0..<100_000 where !model.isScanning { await Task.yield() }` to reach the in-flight state.
  - `twoSavesAtOnceKeepOneRecent` (`:471-480`) — uses `makeRecents()` and `recents.list()`.
  - Fixtures: `Fixtures.text(["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)` (email on line 2), `Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 72)`.
- Conventions: comments are short plain sentences that say why (see the existing doc comments). Tests read as a sentence about the user-visible rule and say why in a `///` line above.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Lint (needs Docker) | `scripts/swift-format.sh lint` | exit 0 |
| Fix style (needs Docker) | `scripts/swift-format.sh fix` | rewrites files in place |
| Fix style without Docker | after a red lint job: `gh run download <run-id> -n swift-format-patch && git apply swift-format.patch` | patch applies |
| Push the branch for CI | `git push -u origin HEAD:advisor/002-wait-for-boxes` | branch on origin |
| Start CI | `gh workflow run ci.yml --ref advisor/002-wait-for-boxes` | "Created workflow_dispatch event" |
| Find the run id | `sleep 10; gh run list --workflow ci.yml --branch advisor/002-wait-for-boxes -L 1 --json databaseId -q '.[0].databaseId'` | a number |
| Wait for CI | `scripts/ci-watch.sh <run-id>` | exit 0; every job `=success` or `=skipped` |
| Read failures | `gh run view <run-id> --log \| grep -E "recorded an issue\|error: -\[\|: error:" \| head -40` | (only on failure) |

There is no Mac. CI on GitHub Actions (`macos-26`) is the only compiler and test runner. A macOS run often queues for 20 minutes or more; one run per finished change is the norm, not one per step. `scripts/ci-watch.sh` reruns jobs cancelled for lack of a runner (up to 3 times) and exits 0 only when every job passed.

## Scope

**In scope**:
- `App/Editor/EditorModel.swift`
- `App/Editor/EditorView.swift` (`exportMenu`, `copy()`, `save()` only)
- `App/Editor/SelectionOverlay.swift` (`armHold` only)
- `Tests/ShottKitTests/EditorModelTests.swift`

**Out of scope**:
- `ShottKit/` (renderer, redactor, TextFinder) — the engine is correct; the bug is in when the model exports.
- `App/Editor/Export.swift` (`ShotPNG`) — disabling Share while work is pending is enough.
- Changing what the Text tool copies (plan 006 does that) or how auto-hide finds details (plan 007).
- Disabling Copy visually while a box is placed: Copy should still work, it just waits. Do not add new UI.

## Git workflow

- Branch: `advisor/002-wait-for-boxes`.
- Commits: semantic, matching `git log` (for example `fix(editor): wait for a box that is still being placed before Copy, Save or Share`). Simple English, no "comprehensive". release-please builds the changelog from `feat` and `fix`. End each commit message with the attribution lines your operator requires.
- Push only this branch, to run CI. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: CI green on the branch, `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.

## Steps

### Step 0: Branch from current main

```bash
git fetch origin
git switch -c advisor/002-wait-for-boxes origin/main
```

**Verify**: `git log -1 --format=%s` prints the latest main commit subject, and the drift check above printed nothing.

### Step 1: Track box placement in the model

In `EditorModel`, next to `scan`, add:

```swift
/// Box work that waits for Vision: a new box, a scope switch, the end of a move. Export and Recent wait for it, so
/// a quick Copy never leaves out a box the user just drew.
@ObservationIgnored private var placement: Task<Void, Never>?
```

and a private helper that runs work after any earlier placement, like `saveToRecents` chains on `saving`:

```swift
private func placing(_ work: @escaping @MainActor () async -> Void) async {
    let earlier = placement
    let task = Task {
        _ = await earlier?.value
        await work()
    }
    placement = task
    await task.value
}
```

Wrap the bodies of `redact(_:)`, `chooseRedactScope(_:)` and `finishReshape()` in `await placing { ... }`. In `chooseRedactScope`, keep the two `redactScope`/`defaults` lines *outside* the wrapper (they must take effect at once); wrap from the `guard let selected` line on. Reference `self` explicitly inside the closures where the compiler asks. If Swift 6 asks for `Sendable`, declare the parameter as `@escaping @MainActor @Sendable () async -> Void`.

Add one function both exports and saves use:

```swift
/// Waits for the look for private details and for any box still being placed, so what leaves the editor has them.
private func settle() async {
    if let scan { _ = await scan.value }
    _ = await placement?.value
}
```

**Verify**: `grep -n "placing {" App/Editor/EditorModel.swift` → 3 matches; `grep -n "func settle" App/Editor/EditorModel.swift` → 1 match.

### Step 2: Export and Recent wait for it

- In `exportPNG()`, replace `if let scan { _ = await scan.value }` with `await settle()`.
- In `saveToRecents()`, inside the `Task<Bool, Never>` body, call `await settle()` after `_ = await earlier?.value` and before `return await writeToRecents()`. Keep `endGesture()` as the first line of `saveToRecents()`.

Do not add `settle()` inside `placing` work or inside `scanForPrivateDetails` (that would wait on itself).

**Verify**: `grep -n "await settle()" App/Editor/EditorModel.swift` → 2 matches; `grep -n "if let scan { _ = await scan.value }" App/Editor/EditorModel.swift` → only inside `settle()`.

### Step 3: Share waits too, and copy/save keep their own model

In `EditorView`:
- `exportMenu`: change `.disabled(model.isScanning)` to `.disabled(model.isScanning || model.pendingSelection != nil)`, and update the comment above it to say Share also waits for a box being placed.
- `copy()` and `save()`: add `let model = model` as the first line inside each function (before `Task {`), so the task keeps the edit it started with even if the stack button switches edits meanwhile.

**Verify**: `grep -n "pendingSelection != nil" App/Editor/EditorView.swift` → 1 match; `grep -n "let model = model" App/Editor/EditorView.swift` → 2 matches.

### Step 4: A still press during a move no longer ends the move half-done

In `SelectionOverlay.armHold(at:)`, do not arm the hold while a box is being reshaped: return early when `action` is `.reshape`. Remove the now-unused `reshaping` local and the `if reshaping { model.endGesture() }` line. A press-and-hold on the picked box then just moves it; the box hides what is under it, so there is nothing to copy there.

**Verify**: `grep -n "reshaping" App/Editor/SelectionOverlay.swift` → no output.

### Step 5: Tests (write them, then run CI once)

Add to `EditorModelTests` (see "Test plan" for the exact cases). Then lint, push, dispatch CI and wait.

**Verify**: `scripts/ci-watch.sh <run-id>` exits 0; `gh run view <run-id> --log | grep -E "anExportRightAfterDrawingABoxHidesIt|aSaveDuringTheScanKeepsWhatItHides"` shows both tests ran (the Swift Testing log names each passed test).

## Test plan

Add to `Tests/ShottKitTests/EditorModelTests.swift`, modelled on `aTurnDuringTheScanStillHidesTheDetail`:

1. `anExportRightAfterDrawingABoxHidesIt` — `Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 72)`; `let placing = Task { await model.redact(PixelRect(x: 0, y: 0, width: 900, height: 300)) }`; yield until `model.pendingSelection != nil`; `#expect(model.pendingSelection != nil)`; `let png = try await model.exportPNG()`; decode with `ImageLoader.decode(png)`; run `TextFinder.recognize(in: decoded, rect: PixelRect(x: 0, y: 0, width: 900, height: 300))` and expect no `.text` item containing `"Shott"`; then `await placing.value`. Without Step 2 this test reads "Hello Shott 123" in the export.
2. `aSaveDuringTheScanKeepsWhatItHides` — email fixture, `let recents = makeRecents()`; start `Task { await model.hidePrivateDetails() }`; yield until `model.isScanning`; `model.apply { $0.backdrop = Backdrop() }` so the edit has a change; `#expect(await model.keepEdits())`; load it back with `try await recents.load(try #require(model.recentID))` and expect `redactions.count == 1`. Without Step 2 the saved edit has 0 boxes.
3. `aShareWaitsForABoxBeingPlaced` is not testable in a unit test (it is a SwiftUI `disabled`); do not write a UI test for it.

Run: CI `Unit tests` step green, including the 2 new tests.

## Done criteria

- [ ] `scripts/ci-watch.sh <run-id>` exits 0 on the branch
- [ ] The 2 new tests exist and appear as passed in the run log
- [ ] `grep -n "if reshaping" App/Editor/SelectionOverlay.swift` → no output
- [ ] `git diff --name-only origin/main` lists only in-scope files
- [ ] `plans/README.md` row 002 updated

## STOP conditions

- An excerpt does not match the live code (drift).
- A new test passes *before* your Step 2 change (it would not be testing the bug) — report it.
- A test hangs: `settle()` waiting on itself means it was called from inside `placing` or the scan. Do not add timeouts; report.
- The fix appears to need changes in `ShottKit/`.

## Maintenance notes

- Any new model function that awaits Vision and then changes the document must run inside `placing { }`, or exports will race it again.
- Reviewers: check that `settle()` is awaited before `document` is read in both `exportPNG` and `writeToRecents`, and that `chooseRedactScope` still remembers the scope immediately.
- Side effect worth keeping: because placements now queue, a quick Text-then-Area switch while Vision reads ends on Area (the last choice), where before the late Text result could overwrite it.
- Deferred: Rotate is not disabled while a box is being placed. A box found before a turn lands in the old orientation. Rare (needs a turn within a second of drawing); handle it like the scan does in round 2 (`Orientation.rotateCW(_:in:quarters:)`) if reported.
