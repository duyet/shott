# Plan 034: Pin setup-xcodegen’s action and checksum the release zip

> **Executor instructions**: Follow this plan step by step. Run every verification command and confirm the expected result before moving on. If anything in "STOP conditions" happens, stop and report. Do not edit `/home/duyet/project/shott`. Work only in the worktree named below. Do not push, do not merge, do not open a PR.
>
> **Drift check (run first)**: `git diff --stat 92d7714..HEAD -- .github/actions/setup-xcodegen/action.yml`
> On any change, re-read the file before editing.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: security
- **Planned at**: commit `92d7714`, 2026-12-20

## Why this matters

`.github/actions/setup-xcodegen/action.yml` runs in CI and in the TestFlight job that holds the distribution certificate and the App Store Connect key. It uses `actions/cache@v4` (a movable tag) and downloads `xcodegen.zip` with no digest. Every workflow already pins that cache action to `0057852bfaa89a56745cba8c7296529d2fc39830`. `screens.yml` already checksums Inter with `sha256sum -c`.

## Current state

`.github/actions/setup-xcodegen/action.yml` (the whole file is 37 lines):

- Line 14: `uses: actions/cache@v4`
- Lines 26–28: `curl` `https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip` then `unzip` with no hash. Default version is `2.49.0`.

`.github/workflows/ci.yml` line 126 is the pin to copy:

```yaml
uses: actions/cache/restore@0057852bfaa89a56745cba8c7296529d2fc39830 # v4
```

`screens.yml` lines 61–63 are the checksum pattern:

```bash
echo "9883fdd4a49d4fb66bd8177ba6625ef9a64aa45899767dde3d36aa425756b11e  $RUNNER_TEMP/inter.zip" | sha256sum -c -
```

## Scope

**In scope**: `.github/actions/setup-xcodegen/action.yml` only.

**Out of scope**: Do not bump XcodeGen. Do not change workflow logic. Do not pin the `rhysd/actionlint` image (plan 030 left container tags alone). Do not add a `Package.resolved`.

## Steps

### Step 1: Pin the cache action

Replace `uses: actions/cache@v4` with:

```yaml
uses: actions/cache@0057852bfaa89a56745cba8c7296529d2fc39830 # v4
```

That is the SHA already used in `ci.yml` and `testflight.yml`. Do not resolve a newer `v4`.

### Step 2: Checksum the zip before unzip

Download `https://github.com/yonaskolb/XcodeGen/releases/download/2.49.0/xcodegen.zip` once, compute `sha256sum`, and fail the step if it does not match. Keep the version input. The hash is of that exact 2.49.0 asset; if a later edit changes `inputs.version`, the hash must change in the same edit.

Verify before unzip, after curl, using `sha256sum -c`. A mismatch must exit non-zero (fail closed).

**Verify**: `sha256sum -c` succeeds on a fresh download of that URL, and a one-byte-corrupted copy fails.

### Step 3: Lint

```bash
docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color .github/actions/setup-xcodegen/action.yml
```

Expected: exit 0. Actionlint may not walk composite actions; if it refuses the path, run it with no path filter and confirm it does not report this file.

## Done criteria

- [ ] The composite action pins `actions/cache` to `0057852bfaa89a56745cba8c7296529d2fc39830 # v4`
- [ ] The 2.49.0 zip is checksum-verified before unzip
- [ ] A wrong hash fails the step
- [ ] No other file changed
- [ ] One commit on `plan/034-xcodegen`

## STOP conditions

- The downloaded zip’s hash cannot be computed (network failure). Do not invent a hash.
- The unzipped tree has no `xcodegen` binary (the cache step’s `find` would then fail in CI).

## Worktree

`/home/duyet/project/shott-034`, branch `plan/034-xcodegen`, from `92d7714`.
