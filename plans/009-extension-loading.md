# Plan 009: "Edit in Shott" shows a spinner with Cancel while it loads, and completes its request only once

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- ShottAction/ActionViewController.swift ShottAction/ActionRootView.swift`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P3
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none (plan 004 changes the inside of `ImageLoader.load` but not its signature; if 004 lands first, rebase and rerun CI)
- **Category**: bug
- **Planned at**: commit `69949d2` (main, after round 2 and the Home top card landed), 2026-12-03

## Why this matters

The share extension ("Edit in Shott") is presented full screen. Until the shared image is loaded it shows only an empty page: no spinner and no way out. Loading can be slow when Photos must first download an iCloud original, so the user sees a blank sheet and may think the app hung. Separately, `finish()` has no guard: a double tap on Done in `ActionFailedView` calls `completeRequest` twice. Round 2 guarded the editor's own close (`trackClosed()` returns false the second time) but not this path.

After this plan the extension shows a spinner and a Cancel button at once, Cancel ends the request, and the request is completed or cancelled exactly once.

## Current state

- `ShottAction/ActionViewController.swift` (whole file is 57 lines). Key parts:
  ```swift
      override func viewDidLoad() {
          super.viewDidLoad()
          view.backgroundColor = UIColor(Theme.page)
          Task { await start() }
      }

      private func start() async {
          let providers = ...
          let root: AnyView
          do {
              let image = try await ImageLoader.load(from: providers, pixelBudget: ImageLoader.extensionPixelCount)
              ...
              root = AnyView(ActionRootView(source: SourceImage(image), onDone: { [weak self] in self?.finish() }))
          } catch {
              root = AnyView(ActionFailedView(onDone: { [weak self] in self?.finish() }))
          }
          embed(root)
      }
      ...
      private func finish() {
          Task { @MainActor in
              await withTaskGroup(of: Void.self) { group in ... flush analytics, at most 2 s ... }
              extensionContext?.completeRequest(returningItems: nil)
          }
      }
  ```
  `embed(_:)` adds a `UIHostingController` as a child pinned to all four edges.
- `ShottAction/ActionRootView.swift` — `ActionRootView` (wraps `EditorView`) and `ActionFailedView` (a `ContentUnavailableView` with an ink capsule Done button: `.foregroundStyle(Theme.page)`, `.background(Theme.ink, in: .capsule)`, `PressScaleButtonStyle()`). Copy that look for Cancel.
- UI rules (AGENTS.md): colors from `App/Design/Theme.swift` only (`Theme.page`, `Theme.ink`), ink capsules for buttons, no Liquid Glass, no `.bordered`, SF Symbols and Dynamic Type.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Lint (needs Docker) | `scripts/swift-format.sh lint` | exit 0 |
| Fix style (needs Docker) | `scripts/swift-format.sh fix` | rewrites files in place |
| Fix style without Docker | after a red lint job: `gh run download <run-id> -n swift-format-patch && git apply swift-format.patch` | patch applies |
| Push the branch for CI | `git push -u origin HEAD:advisor/009-extension-loading` | branch on origin |
| Start CI | `gh workflow run ci.yml --ref advisor/009-extension-loading` | "Created workflow_dispatch event" |
| Find the run id | `sleep 10; gh run list --workflow ci.yml --branch advisor/009-extension-loading -L 1 --json databaseId -q '.[0].databaseId'` | a number |
| Wait for CI | `scripts/ci-watch.sh <run-id>` | exit 0; every job `=success` or `=skipped` |
| Read failures | `gh run view <run-id> --log \| grep -E "recorded an issue\|error: -\[\|: error:" \| head -40` | (only on failure) |

There is no Mac. CI on GitHub Actions (`macos-26`) is the only compiler and test runner. A macOS run often queues for 20 minutes or more; one run per finished change is the norm, not one per step. `scripts/ci-watch.sh` reruns jobs cancelled for lack of a runner (up to 3 times) and exits 0 only when every job passed.

`UITests/ShareExtensionTests.swift` drives the real extension from Photos; it must stay green.

## Scope

**In scope**: `ShottAction/ActionViewController.swift`, `ShottAction/ActionRootView.swift`.

**Out of scope**: `ImageLoader` (plan 004), `EditorView`, a load timeout (Cancel is enough; a timeout could cut off a slow but valid iCloud download).

## Git workflow

- Branch: `advisor/009-extension-loading`.
- Commits: semantic, matching `git log` (for example `fix(extension): show a spinner with Cancel while the shared image loads`). Simple English, no "comprehensive". release-please builds the changelog from `feat` and `fix`. End each commit message with the attribution lines your operator requires.
- Push only this branch, to run CI. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: CI green on the branch, `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.

## Steps

### Step 0: Branch from current main

```bash
git fetch origin
git switch -c advisor/009-extension-loading origin/main
```

**Verify**: `git log -1 --format=%s` prints the latest main commit subject, and the drift check above printed nothing.

### Step 1: A loading view

In `ActionRootView.swift` add `struct ActionLoadingView: View` with `let onCancel: () -> Void`: a centered `ProgressView()` and below it an ink capsule "Cancel" button styled exactly like `ActionFailedView`'s Done, on `Theme.page`. Give the button `.accessibilityIdentifier("action.cancel")`.

**Verify**: `grep -n "struct ActionLoadingView" ShottAction/ActionRootView.swift` → 1 match.

### Step 2: Show it at once, replace it when loading ends

In `ActionViewController`:
- Keep a reference to the current hosting controller (`private var host: UIHostingController<AnyView>?`). Make `embed(_:)` remove the previous child (`willMove(toParent: nil)`, `view.removeFromSuperview()`, `removeFromParent()`) before adding the new one.
- In `viewDidLoad`, embed `ActionLoadingView(onCancel: { [weak self] in self?.cancel() })` before starting `start()`; keep the load `Task` in a property.
- Add `private func cancel()`: cancel the load task, then `extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))`, guarded by the once-flag below. If the load finishes after Cancel, do not embed the editor (check `Task.isCancelled` or the flag before `embed`).

**Verify**: `grep -n "cancelRequest" ShottAction/ActionViewController.swift` → 1 match.

### Step 3: End the request once

Add `private var didEnd = false`. `finish()` and `cancel()` both return immediately when `didEnd` is true and set it to true before doing anything else. Comment: Done can be tapped twice, and a second `completeRequest` is an error.

**Verify**: `grep -c "didEnd" ShottAction/ActionViewController.swift` → at least 4.

### Step 4: CI

**Verify**: `scripts/ci-watch.sh <run-id>` exits 0, including `ShareExtensionTests` (it waits for `tool.redact`, which appears after the spinner).

## Test plan

No unit test: the controller needs an extension host. `ShareExtensionTests.testEditInShottFromPhotosOpensTheFullEditor` covers the happy path end to end. Check the `ui-screenshots` artifact of the CI run: step "4 Editor in the share sheet" must show the editor, not the spinner.

## Done criteria

- [ ] `scripts/ci-watch.sh <run-id>` exits 0
- [ ] `grep -n "action.cancel" ShottAction/ActionRootView.swift` → 1 match
- [ ] `git diff --name-only origin/main` lists only in-scope files
- [ ] `plans/README.md` row 009 updated

## STOP conditions

- An excerpt does not match the live code (drift).
- `ShareExtensionTests` fails twice in a row after the change (and passes on `main`).
- Swapping the hosting controller causes a layout glitch visible in the `ui-screenshots` capture (blank or half-drawn editor).

## Maintenance notes

- Any new way out of the extension must go through `finish()` or `cancel()`, never `extensionContext` directly.
- If a load timeout is ever wanted, show a message with Cancel rather than ending the request.
