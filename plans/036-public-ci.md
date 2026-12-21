# Plan 036: Mask dotted phone numbers, and refuse App Store submit

> **Executor instructions**: Follow this plan step by step. Work only in `/home/duyet/project/shott-036`. Do not edit `/home/duyet/project/shott`. Do not push or merge.
>
> **Drift check**: `git diff --stat 92d7714..HEAD -- scripts/asc_feedback.py scripts/asc_metadata.py .github/workflows/appstore.yml .github/workflows/feedback.yml`

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: security
- **Planned at**: commit `92d7714`, 2026-12-20

## Why this matters

`scripts/asc_feedback.py` line 29 masks emails and phones before a public GitHub issue:

```python
PRIVATE = re.compile(r"[\w.+-]+@[\w-]+(\.[\w-]+)+|\+?\d[\d ()-]{7,}\d")
```

`555.123.4567` has dots, so it is published as-is. `.github/workflows/feedback.yml` runs this on a schedule with `issues: write`. The repo is public.

`.github/workflows/appstore.yml` lines 5–6 say the workflow never submits for review. Lines 41–43 pass `inputs.metadata` through to `asc_metadata.py`. `scripts/asc_metadata.py` lines 335–340 run `step_submit` when the token `submit` is named, and that PATCHes `reviewSubmissions` with `submitted: true` (lines 312–313). An empty input does not submit. A dispatch with metadata `submit` does, and that is not undone by re-running.

## Scope

**In scope**:

- `scripts/asc_feedback.py` (the mask, plus a `--self-check`)
- `.github/workflows/appstore.yml` (reject the token before the script runs)

**Out of scope**: Do not remove `step_submit` from the Python tool (a person at a terminal can still name it). Do not change price, metadata steps, or issue titles beyond the mask. Do not print tester text in CI logs.

## Steps

### Step 1: Mask dotted numbers without eating versions

Extend the phone alternative so these become `[hidden]`:

- `555.123.4567`
- `555-123-4567` and `555 123 4567` (already masked; keep them)
- `+1 (555) 123.4567`
- `+1.555.123.4567`

These must stay visible:

- `0.1.40`, `v0.1.36`
- a year such as `2026`

Prefer a pattern that needs a 10-digit North American grouping or a leading `+`, not "any run of digits and dots". Keep the email alternative as it is.

Add `--self-check` to `asc_feedback.py` that checks the cases above and exits 1 on a miss. It must not call App Store Connect and must not print a sample that still contains a raw number (print pass/fail only).

**Verify**:

```bash
uv run --with 'pyjwt==2.15.1' --with 'cryptography==51.0.0' python scripts/asc_feedback.py --self-check
```

Expected: exit 0. If `uv` is missing, `python3` is fine when `jwt` imports.

### Step 2: Reject submit in the workflow

In `.github/workflows/appstore.yml`, before `python asc_metadata.py`, if any word of `STEPS` is `submit`, print `::error::This workflow never submits for review` and exit 1. `status` stays allowed. An empty `STEPS` still runs every default step, which does not include `submit`.

**Verify**: `docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color .github/workflows/appstore.yml` exits 0.

## Done criteria

- [ ] `--self-check` passes, including a dotted number and a version string that is not masked
- [ ] `appstore.yml` refuses a `submit` token
- [ ] `step_submit` still exists for a local run
- [ ] One commit on `plan/036-public-ci`

## STOP conditions

- The only pattern that masks `555.123.4567` also masks `0.1.40`. Stop and report; do not ship that pattern.

## Worktree

`/home/duyet/project/shott-036`, branch `plan/036-public-ci`, from `92d7714`.
