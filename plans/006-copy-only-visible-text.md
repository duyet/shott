# Plan 006: Copying text never puts what a box hides on the clipboard

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- App/Editor/EditorModel.swift Tests/ShottKitTests/EditorModelTests.swift`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: plans 002 and 003 (same file; 003 makes `orientedImage` optional, which this plan uses)
- **Category**: security (privacy)
- **Planned at**: commit `69949d2` (main, after round 2 and the Home top card landed), 2026-12-03

## Why this matters

The Text tool and a long press on the image read text with Vision and put it on the system clipboard (`UIPasteboard.general`, which Universal Clipboard can sync to the user's other devices). They read `document.orientedImage`, the original pixels, so they also read what the user and auto-hide covered: "Copy all text" in the Text panel copies the emails, card numbers and keys that auto-hide just hid. The canvas shows those areas hidden, so the user has no reason to expect them on the clipboard.

After this plan the Text tool reads the picture with the boxes burned in, exactly as it would be exported (before the crop and backdrop), so it copies only what is visible. Auto-hide and new text boxes still read the original, because they must find the words to hide.

Owner judgment: this changes behavior on purpose. If the owner wants hidden text to stay copyable, reject this plan in `plans/README.md` with that reason.

## Current state

- `App/Editor/EditorModel.swift` (`:627-647`; shifted by plans 002/003, find with `grep -n "func recognize" App/Editor/EditorModel.swift`):
  ```swift
      /// Reads the text and QR codes in `rect`, in source pixels. The editor copies the result.
      func recognize(_ rect: PixelRect) async {
          pendingSelection = rect
          let items = try? await TextFinder.recognize(in: document.orientedImage, rect: rect)
          pendingSelection = nil
          guard let copy = RecognizedCopy(items ?? []) else {
              notice = EditorNotice(message: "No text or QR code found there.")
              return
          }
          recognized = copy
          ...
      }
  ```
  After plan 003, `document.orientedImage` is `CGImage?` and plan 003 already made this function treat nil as no items. `recognizeAll()` and `copyText(at:)` both call `recognize(_:)`, so one change covers the Text panel, the drag in the Text tool and the long press.
- `ShottKit/Redact/Redactor.swift:11` `static func apply(_ redactions: [Redaction], to image: CGImage) throws -> CGImage` — burns redactions whose rects are pixels of `image`. `document.redactions` are in the turned, uncropped frame, the same frame as `orientedImage`, so they can be applied to it directly (no `cropLocalRedactions` needed). It returns the image itself when there are no redactions.
- `App/Editor/EditorView.swift` (`:64-70`) puts `copy.text` on `UIPasteboard.general` when `model.recognized` changes. No change needed there.
- Keep reading the original in `scanForPrivateDetails` and `wordBoxes(in:)`: they decide what to hide.
- Test exemplar: `privateDetailsAreHiddenAsOneUndoStepAndNotTwice` and `theCopiedBarLeavesByItselfOutsideTheTextTool` in `Tests/ShottKitTests/EditorModelTests.swift` (email fixture `Fixtures.text(["Hello Shott team", "Mail jane@example.com"], width: 1100, height: 320, fontSize: 64)`; `model.recognized?.text`).

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Lint (needs Docker) | `scripts/swift-format.sh lint` | exit 0 |
| Fix style (needs Docker) | `scripts/swift-format.sh fix` | rewrites files in place |
| Fix style without Docker | after a red lint job: `gh run download <run-id> -n swift-format-patch && git apply swift-format.patch` | patch applies |
| Push the branch for CI | `git push -u origin HEAD:advisor/006-copy-only-visible-text` | branch on origin |
| Start CI | `gh workflow run ci.yml --ref advisor/006-copy-only-visible-text` | "Created workflow_dispatch event" |
| Find the run id | `sleep 10; gh run list --workflow ci.yml --branch advisor/006-copy-only-visible-text -L 1 --json databaseId -q '.[0].databaseId'` | a number |
| Wait for CI | `scripts/ci-watch.sh <run-id>` | exit 0; every job `=success` or `=skipped` |
| Read failures | `gh run view <run-id> --log \| grep -E "recorded an issue\|error: -\[\|: error:" \| head -40` | (only on failure) |

There is no Mac. CI on GitHub Actions (`macos-26`) is the only compiler and test runner. A macOS run often queues for 20 minutes or more; one run per finished change is the norm, not one per step. `scripts/ci-watch.sh` reruns jobs cancelled for lack of a runner (up to 3 times) and exits 0 only when every job passed.

## Scope

**In scope**: `App/Editor/EditorModel.swift` (`recognize(_:)` only), `Tests/ShottKitTests/EditorModelTests.swift`.

**Out of scope**: `TextFinder` (no API change), `scanForPrivateDetails`, `wordBoxes(in:)`, `EditorView`, `SelectionOverlay`.

## Git workflow

- Branch: `advisor/006-copy-only-visible-text`.
- Commits: semantic, matching `git log` (for example `fix(text): copy only the text a box does not hide`). Simple English, no "comprehensive". release-please builds the changelog from `feat` and `fix`. End each commit message with the attribution lines your operator requires.
- Push only this branch, to run CI. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: CI green on the branch, `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.

## Steps

### Step 0: Branch from current main

```bash
git fetch origin
git switch -c advisor/006-copy-only-visible-text origin/main
```

**Verify**: `git log -1 --format=%s` prints the latest main commit subject, and the drift check above printed nothing.

Also confirm plan 003 has landed: `grep -n "var orientedImage: CGImage?" ShottKit/Render/Orientation.swift` → 1 match. If not, STOP.

### Step 1: Read the picture as it would be exported

In `recognize(_:)`, build the image to read off the main actor, then pass it to `TextFinder.recognize`:

```swift
let doc = document
let visible = await Task.detached(priority: .userInitiated) { () -> CGImage? in
    guard let turned = doc.orientedImage else { return nil }
    return try? Redactor.apply(doc.redactions, to: turned)
}.value
```

If `visible` is nil, show the existing "No text or QR code found there." notice and return (fail closed: never fall back to the original). Otherwise call `TextFinder.recognize(in: visible, rect: rect)`. Keep `pendingSelection` set for the whole wait (set before the detached task, cleared after `TextFinder` returns). Update the doc comment: "Reads the text and QR codes in `rect` as the picture shows them, with every box burned in, so text a box hides never reaches the clipboard."

**Verify**: `grep -n "Redactor.apply" App/Editor/EditorModel.swift` → 1 match, inside `recognize`.

### Step 2: Tests, then CI

**Verify**: `scripts/ci-watch.sh <run-id>` exits 0; new test passes.

## Test plan

In `EditorModelTests.swift`:
1. `copyingTextLeavesOutWhatABoxHides` — email fixture. First `await model.recognize(PixelRect(x: 0, y: 0, width: 1100, height: 320))` and expect `model.recognized?.text` to contain `"jane@example.com"` (control: the fixture is readable). Then `#expect(await model.hidePrivateDetails() == 1)`, `model.clearRecognized()`, recognize the same rect again, and expect the text to contain `"Hello"` but not `"jane@"` and not `"example.com"`.
2. `copyingWithNoBoxesReadsEverything` — `Fixtures.text(["Hello Shott 123"], width: 900, height: 300, fontSize: 72)`, no boxes; recognize the whole image; expect `"Shott"` (no regression for the common case).

## Done criteria

- [ ] `scripts/ci-watch.sh <run-id>` exits 0; 2 new tests pass; existing `EditorModelTests` and `OCRTests` pass
- [ ] `git diff --name-only origin/main` lists only in-scope files
- [ ] `plans/README.md` row 006 updated

## STOP conditions

- The plan 003 check fails, or an excerpt does not match the live code.
- Test 1's control assertion fails (Vision cannot read the fixture on the runner): report, do not weaken the test.
- Text reading becomes noticeably slower in `OCRTests` perf lines (more than 2x): report the numbers.

## Maintenance notes

- Any new feature that reads text for the user to take away (share text, search) must read the burned-in picture, like `recognize`. Features that decide what to hide must read the original.
- Burning in on each recognize costs one full-size burn; the editor's `RenderCache` holds the *cropped* burn, so it cannot be reused here without a second cache. Not worth it unless the Text tool feels slow.
