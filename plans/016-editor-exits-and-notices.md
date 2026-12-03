# Plan 016: Leaving the editor keeps a box still being placed, notices stay long enough to read, and the bar fits large text

> **Executor instructions**: Follow this plan step by step. Run every verification and confirm the expected
> result before the next step. If anything in "STOP conditions" occurs, stop and report. Do not improvise.
> The swarm manager maintains `plans/README.md`; report your result to the manager.
>
> **Drift check (run first)**: `git diff --stat bc7bbed..HEAD -- App/Editor/EditorModel.swift App/Editor/EditorView.swift App/Editor/RedactControls.swift Tests/ShottKitTests/EditorModelTests.swift`
> If an in-scope file changed since this plan was written, compare the "Current state" excerpts with the live
> code first. A mismatch is a STOP condition.

## Status

- **Priority**: P2
- **Effort**: M
- **Risk**: LOW
- **Depends on**: plans/015-area-hides-what-was-drawn.md (same files)
- **Category**: bug
- **Planned at**: commit `bc7bbed`, 2026-12-04
- **Worker**: W2 (editor model)

## Why this matters

Four small faults in the editor, each with a clear cost. A first box drawn right before Back is lost. The notice
that tells the user a line may still be visible is on screen for 1.8 seconds. The Text tool burns every box into
the full image again on each read. The inline bar has a fixed width, so its labels are cut at large text sizes.

## Current state

**A. Lost first box.** `App/Editor/EditorModel.swift:794-803`:

```swift
func keepEdits() async -> Bool {
    guard canUndo else { return true }
    return await saveToRecents()
}
func keepEditsBeforeSuspension() {
    guard canUndo else { return }
```

A new box enters the history only after Vision returns (`redact`, `:487-499`, inside `placing`). On a fresh
screenshot `canUndo` is still false during that wait, so Back returns before `saveToRecents()`, the only place
that waits (`settle()`, `:466-469`, `while isPlacing { ... }`). `switched(to:)` at `:829` has the same guard.

**B. Notices.** `App/Editor/EditorView.swift:441`: `private func show(_ next: Toast, for duration: Duration = .seconds(1.8))`.
The longest notice is 66 characters (`EditorModel.swift:483`). `toastView` and `textResultBar` (`EditorView.swift:382-431`)
are both top overlays with `.padding(.top, 60)`, so they overlap when both show.

**C. Text tool burn.** In `EditorModel.recognize` (about `:713-741`) a detached task calls
`Redactor.apply(document.redactions, to: turned)` on the full turned image for every read, instead of the shared
`renderCache`. The scan and `wordBoxes` (about `:651` and `:690`) call `renderCache.orientedImage(of:)` on the main
actor, which turns the full image there on a cache miss.

**D. Bar at large text.** `App/Editor/RedactControls.swift:246` `.frame(width: CGFloat(columns) * Theme.target)`
(220 points for five colors). The scope switch has two labeled halves at `.footnote` with `lineLimit(1)`
(`:57-73`), and the strength row is `Text Slider Text` at `.caption2` (`:286-295`).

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

**In scope**: `App/Editor/EditorModel.swift`, `App/Editor/EditorView.swift`, `App/Editor/RedactControls.swift`, `Tests/ShottKitTests/EditorModelTests.swift`.

**Out of scope**: `Canvas.swift`, `SelectionOverlay.swift` (W1), `App/Design/Theme.swift` (W6), the Hide panel's height (the CI capture `4-Redact-panel.png` shows Copy fully visible at the default size).

## Git workflow

- The swarm works on `main` in the shared checkout. Touch only your in-scope files. Take the git lock the manager names (`flock`) around every git command.
- Semantic commits, simple English. Example from this repo: `fix(backdrop): build the swatch row before the scroll reader`.
- Do not push, tag or release unless the manager told you to. Never force-push `main`. No PRs.

## Steps

### Step 1: Wait for a box before deciding there is nothing to keep

In `keepEdits()`, `keepEditsBeforeSuspension()` and `switched(to:)` change the guard to `canUndo || isPlacing`.
In `keepEdits`, after `settle()` has run inside `saveToRecents`, an untouched edit must still leave nothing behind:
in `writeToRecents()` add `guard canUndo || recentID != nil else { return true }` as its first line.

Test in `EditorModelTests.swift`: start `redact(rect)` in a `Task` without awaiting it, call `await model.keepEdits()`,
then expect the test `RecentStore` lists one edit with one redaction. Second test: `keepEdits()` on an untouched
model leaves the store empty.

### Step 2: Notices last as long as they take to read

In `EditorView.show` make the default duration depend on the text: `max(1.8, Double(message.count) * 0.06)` seconds
(66 characters gives 4 seconds), capped at 6. Keep explicit durations as they are. In `toastView` use
`.padding(.top, model.recognized == nil ? 60 : 116)` so a notice sits below the Text result bar.

### Step 3: The Text tool reuses the shared burn

In `recognize`, replace the direct `Redactor.apply` with the cache: `try cache.image(for: document, crop: PixelRect(document.orientedSize)) { ...the same burn... }`
(see `ShottKit/Render/RenderCache.swift`, `image(for:crop:burn:)` around line 58, and how `Renderer.render` calls
it at `ShottKit/Render/Renderer.swift:25`). Keep the rule that a failed burn throws and nothing is read. In the
scan and `wordBoxes`, move the `renderCache.orientedImage(of:)` call inside the detached work, the way `recognize`
already does. Read the three functions fully before changing them.

### Step 4: The bar at large text

In `RedactControls.swift` add `@Environment(\.dynamicTypeSize) private var typeSize` to `RedactScopeToggle` and
`RedactStrengthSlider`. When `typeSize.isAccessibilitySize`: the scope halves show only the symbol (the
accessibility label and value stay), and the strength row shows only the slider (its accessibility label names
it). Do not change the default-size look.

**Verify (steps 1-4)**: one CI run green. In the `ui-screenshots` artifact, "2 Box drawn" is unchanged at the default size.

## Test plan

Two unit tests from step 1. Existing `EditorModelTests` for `recognize` and the scan must stay green (they prove the
Text tool still skips hidden text, plan 006).

## Done criteria

- [ ] `grep -n "canUndo || isPlacing" App/Editor/EditorModel.swift` shows three lines
- [ ] `grep -n "seconds(1.8)" App/Editor/EditorView.swift` shows no default argument
- [ ] CI green
- [ ] Only in-scope files changed

## STOP conditions

- The code at the locations in "Current state" does not match the excerpts.
- A verification fails twice after a reasonable fix attempt.
- The fix needs a file outside the in-scope list (another worker owns it). Report the exact change you need.
- `recognize` does not burn the redactions the way section C says. Skip step 3 and report what it does.
- Step 3 makes a plan-006 test fail (hidden text gets copied). Revert step 3 and report.

## Maintenance notes

- A large-text capture of the open bar does not exist yet. Plan 022 (W6) owns `UITests/AccessibilityAuditTests.swift` and adds it.
- Not done here, on purpose: `chooseRedactStrength` writes `UserDefaults` on every slider tick (`EditorModel.swift:522-528`). It is cheap and correct.
