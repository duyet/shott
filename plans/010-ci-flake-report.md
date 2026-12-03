# Plan 010: CI says which UI test passed only on retry, boots the simulator during the build, and the share test waits instead of sleeping

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- .github/workflows/ci.yml UITests/ShareExtensionTests.swift`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: tests / dx
- **Planned at**: commit `69949d2` (main, after round 2 and the Home top card landed), 2026-12-03

## Why this matters

1. **Hidden flakes.** CI runs the UI tests with `-retry-tests-on-failure -test-iterations 2`, and only reports failures when the step fails. A test that fails and then passes on retry leaves a green run and no trace. The green main run 47098786395 logged "Executed 18 tests, with 1 failure (0 unexpected)" for 17 UI test methods, which looks like exactly that. This app has real races (auto-hide against Copy, the extension's save against the app reading Recent), so a race that comes back would be retried away.
2. **Serial boot.** In that run, "Boot the simulator" took about 166 s *after* a 68 s build. Starting the boot before the build lets the two overlap. Every landing waits on this job, and macOS runners are scarce (round 1 W7).
3. **A sleep in the one end-to-end extension test.** `ShareExtensionTests` taps Copy, sleeps 2 s, then relaunches the app and expects the edit in Recent. The extension holds the "Copied" state for about 1 s and then flushes analytics for up to 2 s before it ends, so on a slow runner the sleep is too short; it is a likely source of the retry above.

## Current state

- `.github/workflows/ci.yml` (line numbers):
  - `:90-106` "Pick an iPhone simulator" — writes `SIM_UDID` to `$GITHUB_ENV` (`:103`).
  - `:108-120` "Generate project", "Build for testing".
  - `:132-138` "Boot the simulator":
    ```yaml
          - name: Boot the simulator
            run: |
              xcrun simctl bootstatus "$SIM_UDID" -b
              # Apple's marketing status bar, so the store captures read 9:41 with full bars.
              xcrun simctl status_bar "$SIM_UDID" override --time 9:41 ...
              # A screenshot in Photos, so the share sheet test can send it to "Edit in Shott".
              xcrun simctl addmedia "$SIM_UDID" docs/launch/readme/editor.png
    ```
  - `:154-168` "UI tests" — `-retry-tests-on-failure -test-iterations 2`, output in `test-ui.log` (`tee test-ui.log | tail -n 120`).
  - `:175-183` "Accessibility audit report" (added by round 2) — the pattern to copy: `if: ${{ !cancelled() && steps.build.outcome == 'success' }}`, a `{ ... } | tee -a "$GITHUB_STEP_SUMMARY"` block, never fails the job.
- XCTest prints one line per attempt: `Test Case '-[ShottUITests.VisualTourTests testStackSwitchesBetweenRecentEdits]' passed (58.631 seconds).` A retried test prints a `failed` line and then a `passed` line for the same name.
- `UITests/ShareExtensionTests.swift:58-65`:
  ```swift
          photos.descendants(matching: .any)["export.copy"].firstMatch.tap()
          Thread.sleep(forTimeInterval: 2)
          attach("5 Copied from the share sheet", photos)

          // The copied edit is in the app's Recent.
          shott.launchArguments = []
          shott.launch()
          XCTAssertTrue(shott.buttons["recent.0"].waitForExistence(timeout: 10), "The edit is not in Recent")
  ```
  `let redact = photos.descendants(matching: .any)["tool.redact"].firstMatch` is defined at `:51`.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Lint (needs Docker) | `scripts/swift-format.sh lint` | exit 0 |
| Fix style (needs Docker) | `scripts/swift-format.sh fix` | rewrites files in place |
| Fix style without Docker | after a red lint job: `gh run download <run-id> -n swift-format-patch && git apply swift-format.patch` | patch applies |
| Push the branch for CI | `git push -u origin HEAD:advisor/010-ci-flake-report` | branch on origin |
| Start CI | `gh workflow run ci.yml --ref advisor/010-ci-flake-report` | "Created workflow_dispatch event" |
| Find the run id | `sleep 10; gh run list --workflow ci.yml --branch advisor/010-ci-flake-report -L 1 --json databaseId -q '.[0].databaseId'` | a number |
| Wait for CI | `scripts/ci-watch.sh <run-id>` | exit 0; every job `=success` or `=skipped` |
| Read failures | `gh run view <run-id> --log \| grep -E "recorded an issue\|error: -\[\|: error:" \| head -40` | (only on failure) |
| Step timings | `gh run view <run-id> --json jobs -q '.jobs[] \| select(.name=="build-test") \| .steps[] \| "\(.name) \(.startedAt) \(.completedAt)"'` | start and end per step |
| Lint workflows | `docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color` | exit 0 |

There is no Mac. CI on GitHub Actions (`macos-26`) is the only compiler and test runner. A macOS run often queues for 20 minutes or more; one run per finished change is the norm, not one per step. `scripts/ci-watch.sh` reruns jobs cancelled for lack of a runner (up to 3 times) and exits 0 only when every job passed.

## Scope

**In scope**: `.github/workflows/ci.yml` (the `build-test` job only), `UITests/ShareExtensionTests.swift`.

**Out of scope**: the retry flags themselves (keep `-retry-tests-on-failure -test-iterations 2`; runner capacity makes a hard fail on flakes too costly for now), the lint and actionlint jobs, other UI tests, Xcode selection.

## Git workflow

- Branch: `advisor/010-ci-flake-report`.
- Commits: semantic, matching `git log` (for example `ci: report UI tests that pass only on retry`). Simple English, no "comprehensive". release-please builds the changelog from `feat` and `fix`. End each commit message with the attribution lines your operator requires.
- Push only this branch, to run CI. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: CI green on the branch, `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.

## Steps

### Step 0: Branch from current main

```bash
git fetch origin
git switch -c advisor/010-ci-flake-report origin/main
```

**Verify**: `git log -1 --format=%s` prints the latest main commit subject, and the drift check above printed nothing.

### Step 1: Report retried UI tests

Add a step right after "UI tests" (before "Export UI screenshots"), named "UI tests that needed a retry", with `if: ${{ !cancelled() && steps.build.outcome == 'success' }}`. It must never fail the job. Logic:
- Extract `<name> <result>` pairs from `test-ui.log` with `grep -oE "Test Case '-\[[^]]+\]' (passed|failed)"`.
- A name that has both a `failed` and a `passed` line passed on retry.
- For each such name, print `::warning title=UI test passed on retry::<name>` and add it to a "## UI tests that needed a retry" section in `$GITHUB_STEP_SUMMARY` (write "None" when the list is empty).
- End with `|| true` on the pipeline so an empty grep does not fail the step.

**Verify**: actionlint exit 0; after CI, the run's summary has the "UI tests that needed a retry" section.

### Step 2: Start the boot before the build

At the end of "Pick an iPhone simulator", add `xcrun simctl boot "$UDID" || true` with a comment: the boot runs while the project builds; "Boot the simulator" still waits for it. Keep `bootstatus -b`, the status bar override and `addmedia` where they are.

**Verify**: with the step-timings command, "Boot the simulator" takes less time than in the latest green main run (`gh run list --workflow ci.yml --branch main --status success -L 1 --json databaseId -q '.[0].databaseId'`). Report both numbers. If it is not faster, keep the change only if the whole `build-test` job is not slower.

### Step 3: Wait for the extension to end instead of sleeping

Replace `Thread.sleep(forTimeInterval: 2)` with `XCTAssertTrue(redact.waitForNonExistence(timeout: 15), "Edit in Shott did not close after Copy")`. Keep the attachment after it.

**Verify**: `grep -n "Thread.sleep" UITests/ShareExtensionTests.swift` → no output.

### Step 4: CI

**Verify**: `scripts/ci-watch.sh <run-id>` exits 0; the summary shows the new section; `ShareExtensionTests` passed.

## Test plan

The workflow step is tested by the run itself: read its summary. First try the parser on a real log: `gh run view 47098786395 --log | grep -oE "Test Case '-\[[^]]+\]' (passed|failed)"`. When this plan was written, the downloaded log was cut short and showed only one line, so it may not be usable. If it lists a test with both lines, the parser must flag that test. To check the parser once without waiting for a flake, run the same `grep`/logic locally on a small hand-written sample log containing one name with both a `failed` and a `passed` line and one with only `passed`; it must list only the first.

## Done criteria

- [ ] `scripts/ci-watch.sh <run-id>` exits 0
- [ ] The run summary has "UI tests that needed a retry"
- [ ] `grep -n "Thread.sleep" UITests/ShareExtensionTests.swift` → no output
- [ ] Boot timings reported (before and after)
- [ ] `git diff --name-only origin/main` lists only in-scope files
- [ ] `plans/README.md` row 010 updated

## STOP conditions

- An excerpt does not match the live code (drift).
- `waitForNonExistence` is unavailable with the CI Xcode (compile error): report; do not reintroduce a sleep.
- The early boot makes "Build for testing" fail or time out.

## Maintenance notes

- Read the new summary section when a run is green but slow. A test that shows up there on two main runs in a row is a real flake: fix it or file an issue.
- If runner capacity improves (round 1 W7), consider failing the job when the same test needs a retry twice in a row.
