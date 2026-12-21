# Plan 035: The TestFlight gate ignores slice CI runs

> **Executor instructions**: Follow this plan step by step. Work only in `/home/duyet/project/shott-035`. Do not edit `/home/duyet/project/shott`. Do not push or merge.
>
> **Drift check**: `git diff --stat 92d7714..HEAD -- .github/workflows/testflight.yml .github/workflows/ci.yml`
> On any change, re-read the gate step before editing.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: security
- **Planned at**: commit `92d7714`, 2026-12-20

## Why this matters

`.github/workflows/testflight.yml` lines 53–88 take `gh run list --workflow ci.yml --commit "$sha" --limit 1` and treat `conclusion == success` as green. `ci.yml` lines 14–18 say an `only=` run is not a green run for a tag. `ci.yml` lines 402–403 skip "Select newest Xcode for the device build" when `only` is set, and that slice can still finish `success`. The newest run on the SHA can be that slice, so the gate can upload while the full suite is still running or has failed.

The same loop (lines 53–56) walks to an ancestor as soon as the tagged SHA has no run row, with no wait for a run that is about to be created.

## Current state

The gate is the step "Require a green CI run on this code" in `.github/workflows/testflight.yml` (about lines 47–88). It already waits up to 100 minutes for the chosen run, and reruns once if that run was cancelled.

A full run executes the device-build step. A slice run skips it (`if: ${{ !inputs.only }}`). `perf=true` and `film=true` still run that step; those are acceptable greens.

## Scope

**In scope**: the gate step in `.github/workflows/testflight.yml` only.

**Out of scope**: `ci.yml` job logic, signing, upload, caching.

## Steps

### Step 1: Wait before walking backward

For the tagged SHA (`GITHUB_SHA`) only: if `gh run list` returns no `ci.yml` row, poll for up to 3 minutes (about 6 tries, 30 seconds apart) before taking an ancestor. Ancestors are still capped at 20 commits. A docs-only tag that CI will never schedule still falls through to an ancestor after that wait, which is the existing behavior.

### Step 2: Accept only a full run

List up to 20 runs on the candidate SHA (`--limit 20`), not 1. A run is full when `gh run view <id> --json jobs` shows a step named `Select newest Xcode for the device build` whose conclusion is not `skipped`. Prefer a full run over a slice.

- If a full run is still in progress, wait for that run (the existing 100 minute deadline and the one cancelled-rerun stay).
- If the newest completed full run succeeded, pass.
- If it failed, failed the gate. Do not accept a successful slice instead.
- If the SHA has only slice runs, keep walking to an older SHA that has a full run. Do not treat a slice `success` as green.

### Step 3: Lint

```bash
docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color .github/workflows/testflight.yml
```

Expected: exit 0.

## Done criteria

- [ ] A successful `only=` run cannot satisfy the gate while a full run on that SHA failed or is still running
- [ ] The tagged SHA is polled briefly before an ancestor is used
- [ ] The cancelled-rerun and the 100 minute wait still apply to the full run
- [ ] `actionlint` exits 0
- [ ] One commit on `plan/035-ci-gate`

## STOP conditions

- You cannot tell a slice run from a full run with `gh run view` (the step name changed). Stop and report the job JSON instead of guessing.

## Worktree

`/home/duyet/project/shott-035`, branch `plan/035-ci-gate`, from `92d7714`.
