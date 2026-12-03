# Plan 008: Auto-hide skips a private detail only when a box already hides all of it

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- ShottKit/Redact/Redactor.swift Tests/ShottKitTests/RedactTests.swift`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P3
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: bug (privacy)
- **Planned at**: commit `69949d2` (main, after round 2 and the Home top card landed), 2026-12-03

## Why this matters

Round 2 fixed **X12** (auto-hide skipped a detail when any box's outline contained it) by adding `Redaction.hides`. This plan revisits that fix, because the new rule still lets half a detail through. `Redaction.hides` treats a detail as hidden by a text box when the summed overlap of the box's word boxes is at least 50% of the detail. Overlapping word boxes count twice, and the raw word boxes are used, not the padded bars that are actually burned in. When a hand-drawn text box covers half of an email, the wand skips that email and the other half stays visible.

Round 2 also changed pixelate block sizes (R6). That is not revisited here: round 2 judged it on the CI captures of run 47107423997, where no word showed through at any strength.

## Current state

- `ShottKit/Redact/Redactor.swift` (end of file):
  ```swift
  extension Redaction {
      func hides(_ box: PixelRect) -> Bool {
          switch target {
          case .area:
              return rect.cgRect.contains(box.cgRect)
          case .text(let words):
              let hidden = words.reduce(0.0) { sum, word in
                  let overlap = word.cgRect.intersection(box.cgRect)
                  return sum + (overlap.isNull ? 0 : Double(overlap.width * overlap.height))
              }
              return hidden * 2 >= Double(box.width * box.height)
          }
      }
  }
  ```
  `Redactor.padded(_:)` (same file) is the margin the burn-in actually adds around each word.
- Caller: `App/Editor/EditorModel.swift` auto-hide filter (`:586-591`): `return !existing.contains { old in words.allSatisfy(old.hides) }`.
- Tests (`Tests/ShottKitTests/RedactTests.swift`): the `hides` test at `:243-253` (`text.hides(word)` true, `text.hides(other)` false for a detail only inside the outline, area box hides all it covers).

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Lint (needs Docker) | `scripts/swift-format.sh lint` | exit 0 |
| Fix style (needs Docker) | `scripts/swift-format.sh fix` | rewrites files in place |
| Fix style without Docker | after a red lint job: `gh run download <run-id> -n swift-format-patch && git apply swift-format.patch` | patch applies |
| Push the branch for CI | `git push -u origin HEAD:advisor/008-hides-full-cover` | branch on origin |
| Start CI | `gh workflow run ci.yml --ref advisor/008-hides-full-cover` | "Created workflow_dispatch event" |
| Find the run id | `sleep 10; gh run list --workflow ci.yml --branch advisor/008-hides-full-cover -L 1 --json databaseId -q '.[0].databaseId'` | a number |
| Wait for CI | `scripts/ci-watch.sh <run-id>` | exit 0; every job `=success` or `=skipped` |
| Read failures | `gh run view <run-id> --log \| grep -E "recorded an issue\|error: -\[\|: error:" \| head -40` | (only on failure) |

There is no Mac. CI on GitHub Actions (`macos-26`) is the only compiler and test runner. A macOS run often queues for 20 minutes or more; one run per finished change is the norm, not one per step. `scripts/ci-watch.sh` reruns jobs cancelled for lack of a runner (up to 3 times) and exits 0 only when every job passed.

## Scope

**In scope**: `ShottKit/Redact/Redactor.swift` (`hides` only), `Tests/ShottKitTests/RedactTests.swift`.

**Out of scope**: pixelate block sizes and blur strengths (round 2 R6 and R7, judged on CI captures), the auto-hide filter in `EditorModel`.

## Git workflow

- Branch: `advisor/008-hides-full-cover`.
- Commits: semantic, matching `git log` (for example `fix(redact): skip only a private detail that a box hides in full`). Simple English, no "comprehensive". release-please builds the changelog from `feat` and `fix`. End each commit message with the attribution lines your operator requires.
- Push only this branch, to run CI. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: CI green on the branch, `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.

## Steps

### Step 0: Branch from current main

```bash
git fetch origin
git switch -c advisor/008-hides-full-cover origin/main
```

**Verify**: `git log -1 --format=%s` prints the latest main commit subject, and the drift check above printed nothing.

### Step 1: Count a detail as hidden only when one burned-in word covers it

Replace the `.text` branch of `hides` with: `words.contains { Redactor.padded($0).cgRect.contains(box.cgRect) }`. Update the doc comment: a text box hides a detail only when the padded bar of one of its words covers all of it; anything less, and auto-hide adds its own box (a duplicate box is harmless, a half-hidden detail is not).

Add a test next to the existing `hides` test: a text box whose only word covers the left half of a detail box → `hides` is false. Keep the existing expectations (`text.hides(word)` must stay true: a padded word contains itself).

**Verify**: `grep -n "hidden \* 2" ShottKit/Redact/Redactor.swift` → no output.

### Step 2: CI

**Verify**: `scripts/ci-watch.sh <run-id>` exits 0; `privateDetailsAreHiddenAsOneUndoStepAndNotTwice` in `EditorModelTests` still passes (the wand adds nothing the second time).

## Test plan

Covered in Step 1. All existing `RedactTests`, `TextBarTests`, `OCRTests` and `EditorModelTests` must pass.

## Done criteria

- [ ] `scripts/ci-watch.sh <run-id>` exits 0
- [ ] The new `hides` test passes
- [ ] `git diff --name-only origin/main` lists only in-scope files
- [ ] `plans/README.md` row 008 updated

## STOP conditions

- An excerpt does not match the live code (drift).
- `privateDetailsAreHiddenAsOneUndoStepAndNotTwice` fails after Step 1 (the wand boxes a detail twice): report the two boxes' rects.
- The existing `hides` test at `RedactTests.swift:243-253` fails after Step 1 (its `other` box falls inside a word's padded margin): report the rects; do not move the test's boxes without saying so.

## Maintenance notes

- `hides` is only used to avoid duplicate auto-hide boxes; erring toward "not hidden" costs one extra box.
