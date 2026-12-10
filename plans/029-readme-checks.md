# Plan 029: The README names the checks CI runs, so a contributor can run them first

> **Executor instructions**: Follow this plan step by step. If anything in "STOP conditions" happens, stop and report.
>
> **Drift check (run first)**: `git diff --stat e3570d5..HEAD -- README.md`
> On any change, compare the excerpt below with the live README; on a mismatch, STOP.

## Status

- **Priority**: P3
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: docs / dx
- **Planned at**: commit `e3570d5`, 2026-12-09

## Why this matters

CI enforces more than a build: `scripts/check-rules.sh` (the AGENTS.md code rules), `swift-format` lint via
`scripts/swift-format.sh`, and `actionlint` on the workflows. The README's "Build from source" section does not
mention any of them, so a contributor (or an agent) only learns about a format or rules failure from a red CI run
minutes later. Three lines in the README make the feedback loop local.

## Current state

`README.md`, the "Build from source" section:

```markdown
Run the **Shott** scheme on an iOS 26 simulator. The app uses Swift 6, Apple frameworks and two analytics packages
(Firebase Analytics and PostHog), which Swift Package Manager resolves on the first build.

CI builds and tests every push to `main`. The UI tests attach their captures to the run as the `ui-screenshots` artifact.
```

The commands, as CI runs them (`.github/workflows/ci.yml`):
- `scripts/check-rules.sh`
- `scripts/swift-format.sh lint` (Docker; `fix` rewrites)
- `docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color`
- `scripts/ci-watch.sh <run-id>` waits on a run and reruns capacity-cancelled jobs.

## Scope

**In scope**:
- `README.md`

**Out of scope**:
- Any code, script or workflow. If a command is wrong, that is a separate finding: report it, do not fix it here.

## Steps

### Step 1: Add a "Checks" paragraph

After the "CI builds and tests..." paragraph, add:

```markdown
Before pushing, run the checks CI runs: `scripts/check-rules.sh` for the code rules in `AGENTS.md`,
`scripts/swift-format.sh lint` for style (Docker; `fix` rewrites in place), and actionlint for the workflows.
`scripts/ci-watch.sh <run-id>` waits on a run and reruns jobs cancelled for lack of a runner.
```

Keep the line wrapping near 120 columns and the README's plain English.

**Verify**: `grep -n "check-rules.sh" README.md` prints the new line; `git diff --stat` shows only `README.md`.

## Test plan

No code changes. A reviewer checks each named command exists in `scripts/` and in `ci.yml`.

## Done criteria

- [ ] The README names all three checks.
- [ ] Every named command exists (`ls scripts/check-rules.sh scripts/swift-format.sh scripts/ci-watch.sh`).
- [ ] Only `README.md` modified; `plans/README.md` row updated.

## STOP conditions

- The README section has been rewritten since this plan.
- A named script no longer exists.

## Maintenance notes

- When CI gains or drops a check, this paragraph and `ci.yml` must change together.
