# Plan 011: A CI check keeps the AGENTS.md code rules true, and stray reference images stay out of git

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- .gitignore App/Editor/Panels/BackdropPanel.swift .github/workflows/ci.yml scripts`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none (it edits the `lint` job of `ci.yml`; plan 010 edits the `build-test` job of the same file, so land one, then rebase the other)
- **Category**: dx / tech debt
- **Planned at**: commit `69949d2` (main), 2026-12-03

## Why this matters

AGENTS.md states hard rules that agents keep breaking by accident because nothing checks them: `ShottKit/` has no SwiftUI; every setting is read from `SharedContainer.defaults`, never `UserDefaults.standard` (or the share extension cannot see it); no Liquid Glass or `.bordered` controls; every color comes from `Theme` (one coral accent). Most agents work on this repo without a Mac, so the first sign of a broken rule is a reviewer or a TestFlight tester. Today every rule holds except one: `BackdropPanel.swift` uses `Color.accentColor` three times instead of `Theme.accent`. `Color.accentColor` follows the tint of whatever hosts the view, while `Theme.accent` is fixed (`Theme.swift:13`: "fixed here so it never follows a tint").

A grep check in the ubuntu `lint` job costs seconds and turns each rule into a red CI line.

Separately, `design-refs/` (11 MB of third-party reference screenshots) sits untracked in the working tree. AGENTS.md says "Ship no third-party or Shottr assets"; one `git add -A` would commit them to a public repo.

## Current state

- `App/Design/Theme.swift:13-14`:
  ```swift
      /// The one accent: the coral of the AccentColor asset, fixed here so it never follows a tint.
      static let accent = Color(hex: 0xFF6B4A)
  ```
- `App/Editor/Panels/BackdropPanel.swift` — the selection rings:
  - `:148` `Circle().strokeBorder(Color.accentColor, lineWidth: 2.5)`
  - `:287` `.strokeBorder(Color.accentColor, lineWidth: 2.5)`
  - `:365` `.strokeBorder(Color.accentColor, lineWidth: 2.5)`
- `UserDefaults.standard` today (both allowed: one resets defaults for UI tests, one reads the per-app appearance before the shared container matters):
  - `App/ShottApp.swift:11` `UserDefaults.standard.removePersistentDomain(forName: id)`
  - `App/Home/HomeView.swift:172` `switch UserDefaults.standard.string(forKey: "appearance") {`
- `git grep -l "import SwiftUI" -- ShottKit` → nothing. `git grep -nE "glassEffect|buttonStyle\(\.glass|\.bordered" -- App ShottAction` → nothing.
- `.github/workflows/ci.yml:30-60` — the `lint` job (`ubuntu-latest`): checkout, "swift-format lint" (`scripts/swift-format.sh lint`), "swift-format patch", upload. Shell scripts in `scripts/` use `#!/usr/bin/env bash` and `set -euo pipefail` (see `scripts/ci-watch.sh`).
- `.gitignore` has no entry for `design-refs/`. `git status --short` shows `?? design-refs/`.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Lint (needs Docker) | `scripts/swift-format.sh lint` | exit 0 |
| Fix style (needs Docker) | `scripts/swift-format.sh fix` | rewrites files in place |
| Fix style without Docker | after a red lint job: `gh run download <run-id> -n swift-format-patch && git apply swift-format.patch` | patch applies |
| Push the branch for CI | `git push -u origin HEAD:advisor/011-rule-check` | branch on origin |
| Start CI | `gh workflow run ci.yml --ref advisor/011-rule-check` | "Created workflow_dispatch event" |
| Find the run id | `sleep 10; gh run list --workflow ci.yml --branch advisor/011-rule-check -L 1 --json databaseId -q '.[0].databaseId'` | a number |
| Wait for CI | `scripts/ci-watch.sh <run-id>` | exit 0; every job `=success` or `=skipped` |
| Read failures | `gh run view <run-id> --log \| grep -E "recorded an issue\|error: -\[\|: error:" \| head -40` | (only on failure) |
| Run the rule check | `scripts/check-rules.sh` | exit 0, prints nothing or one ok line |
| Lint workflows | `docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color` | exit 0 |

There is no Mac. CI on GitHub Actions (`macos-26`) is the only compiler and test runner. A macOS run often queues for 20 minutes or more; one run per finished change is the norm, not one per step. `scripts/ci-watch.sh` reruns jobs cancelled for lack of a runner (up to 3 times) and exits 0 only when every job passed.

## Scope

**In scope**: `.gitignore`, `App/Editor/Panels/BackdropPanel.swift` (the three `Color.accentColor` uses only), new `scripts/check-rules.sh`, the `lint` job of `.github/workflows/ci.yml`.

**Out of scope**: deleting `design-refs/` (it is the owner's; only ignore it), radii and fonts drift (round 1 Y6 and round 2 Y8 own those), the `build-test` job, swift-format config.

## Git workflow

- Branch: `advisor/011-rule-check`.
- Commits: semantic, matching `git log` (for example `ci: check the AGENTS.md code rules in the lint job`). Simple English, no "comprehensive". release-please builds the changelog from `feat` and `fix`. End each commit message with the attribution lines your operator requires.
- Push only this branch, to run CI. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: CI green on the branch, `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.
Use two commits: `fix(ui): take the selection ring color from Theme` first, then the `ci:` commit with the script.

## Steps

### Step 0: Branch from current main

```bash
git fetch origin
git switch -c advisor/011-rule-check origin/main
```

**Verify**: `git log -1 --format=%s` prints the latest main commit subject, and the drift check above printed nothing.

### Step 1: Ignore the reference images

Add to `.gitignore`, under a comment "Design references with third-party screenshots: never commit":
```
design-refs/
```

**Verify**: `git status --short | grep design-refs` → no output; `ls design-refs | head -1` still lists a file (nothing was deleted).

### Step 2: Use the Theme accent

Replace the three `Color.accentColor` in `BackdropPanel.swift` with `Theme.accent`. Nothing else in the file.

**Verify**: `git grep -n "Color.accentColor" -- App ShottAction` → no output; `git diff --stat` shows 3 changed lines in that file.

### Step 3: Write `scripts/check-rules.sh`

A bash script (`set -euo pipefail`, run from the repo root via `cd "$(dirname "$0")/.."`) that uses `git grep` (tracked files only) and fails with one clear line per broken rule, naming the AGENTS.md rule:

| Rule | Check | Allowed |
|---|---|---|
| ShottKit is pure engine code | `git grep -n "import SwiftUI" -- ShottKit` | none |
| Settings come from `SharedContainer.defaults` | `git grep -n "UserDefaults.standard" -- App ShottAction ShottKit` | lines in `App/ShottApp.swift` and `App/Home/HomeView.swift` that are listed by file and by text (`removePersistentDomain`, `string(forKey: "appearance")`), not by line number |
| No Liquid Glass or system bordered controls | `git grep -nE "glassEffect\|buttonStyle\(\.glass\|\.bordered" -- App ShottAction` | none |
| One accent from Theme | `git grep -n "Color.accentColor" -- App ShottAction` | none |

Note: `git grep` exits 1 on no match; handle that (`|| true` on the capture, then test for empty output). Collect every failure, print them all, exit 1 if any. On success print `rules ok`. Make it executable (`chmod +x`, and `git add --chmod=+x` if needed).

**Verify**: `scripts/check-rules.sh` → prints `rules ok`, exit 0. Then add a temporary line `import SwiftUI` to any file under `ShottKit/` (do not commit), `git add` it, run the script → exit 1 naming the rule; `git restore --staged --worktree` that file.

### Step 4: Run it in CI

In `ci.yml`'s `lint` job, add a step after checkout, before "swift-format lint":
```yaml
      - name: AGENTS.md rules
        run: scripts/check-rules.sh
```

**Verify**: actionlint exit 0.

### Step 5: CI

**Verify**: `scripts/ci-watch.sh <run-id>` exits 0; `gh run view <run-id> --log | grep "rules ok"` → 1 line.

## Test plan

The script is tested in Step 3 by a deliberate violation (staged, never committed). The Swift change is a color swap with no logic; CI's build and UI tests cover it (the Backdrop panel is in the `ui-screenshots` captures: the selected swatch keeps its coral ring).

## Done criteria

- [ ] `scripts/check-rules.sh` exits 0 on the branch and 1 with a deliberate violation
- [ ] `git grep -n "Color.accentColor"` → no output
- [ ] `git status --short` no longer lists `design-refs/`, and the folder still exists
- [ ] `scripts/ci-watch.sh <run-id>` exits 0
- [ ] `git diff --name-only origin/main` lists only in-scope files
- [ ] `plans/README.md` row 011 updated

## STOP conditions

- An excerpt does not match the live code (drift).
- The rule check finds a violation other than the three `Color.accentColor` lines: do not fix it here; report the file and line (it may be a deliberate exception that AGENTS.md should name).
- `design-refs/` turns out to be tracked on `origin/main` (`git ls-files design-refs | head -1` prints something): report; do not `git rm`.

## Maintenance notes

- When AGENTS.md gains a rule that a grep can check, add a row to `check-rules.sh` in the same commit.
- A new allowed `UserDefaults.standard` use must be named in the script with the reason, so the exception is reviewed.
