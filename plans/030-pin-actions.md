# Plan 030: Every GitHub Action is pinned to a commit, not a movable tag

> **Executor instructions**: Follow this plan step by step. Run every verification command and confirm the expected
> result before moving on. If anything in "STOP conditions" happens, stop and report.
>
> **Drift check (run first)**: `git diff --stat e3570d5..HEAD -- .github/workflows/`
> On any change, re-check the `uses:` lines before proceeding.

## Status

- **Priority**: P2
- **Effort**: M
- **Risk**: LOW
- **Depends on**: none
- **Category**: security
- **Planned at**: commit `e3570d5`, 2026-12-09

## Why this matters

Every workflow uses floating major tags (`actions/checkout@v7`, `googleapis/release-please-action@v5`, ...).
A tag is movable: a compromised or malicious release of any of those actions would run inside jobs that hold the
App Store Connect key, the distribution certificate, the Cloudflare token and a write-scoped `GITHUB_TOKEN`.
Pinning each `uses:` to a full commit SHA, with the version in a comment, is GitHub's own hardening guidance
for exactly this reason. Nothing about the app changes.

The repo is public, so do not add anything secret in comments.

## Current state

`.github/workflows/` (7 files) uses, by tag:
- `actions/checkout@v7` - ci, testflight, screens, site, appstore, release-please (the "Note the release" step), feedback
- `actions/cache@v4`, `actions/cache/restore@v4`, `actions/cache/save@v4` - ci, testflight
- `actions/upload-artifact@v7` - ci, testflight
- `actions/setup-node@v7` - site
- `actions/setup-python@v5` - feedback, appstore
- `astral-sh/setup-uv@v7` - screens
- `googleapis/release-please-action@v5` - release-please
- `./.github/actions/setup-xcodegen` - a local action, leave it.

## Commands you will need

| Purpose | Command | Expected on success |
|---------|---------|---------------------|
| Resolve a tag | `gh api repos/<owner>/<repo>/commits/<tag> --jq .sha` | a 40-char SHA |
| Compile + test | `gh workflow run ci.yml --ref <branch>`, then `scripts/ci-watch.sh <run-id>` | exit 0 |

`gh api` needs network and an authenticated `gh`. This machine has `gh` for the repo's own operations; if the
API calls fail, STOP (do not guess SHAs).

## Scope

**In scope**:
- `.github/workflows/*.yml`

**Out of scope**:
- `./.github/actions/setup-xcodegen` (local, no pin).
- Any workflow logic (jobs, steps, permissions) - only the `uses:` refs change.
- `docker run ... rhysd/actionlint` image tag in `ci.yml` (a container tag, not an action; note it, do not change it).

## Steps

### Step 1: Resolve every tag to its commit

For each action above run, e.g.:

```bash
gh api repos/actions/checkout/commits/v7 --jq .sha
```

Record owner/repo, tag, SHA. The subpath actions (`actions/cache/restore`) share the `actions/cache` repo.

**Verify**: each command printed a 40-character hex SHA.

### Step 2: Replace each tag

Rewrite each `uses:` line as:

```yaml
uses: actions/checkout@<SHA> # v7
```

Keep the file's formatting; keep the version comment so a human can tell what it is. Do it for every occurrence
in all seven files.

**Verify**: `grep -rnE 'uses: [^#]*@v[0-9]' .github/workflows/` prints nothing (except the local action if it has no @).

### Step 3: Lint and run

**Verify**: `docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color` exits 0, and one CI run on a
branch is green (the workflows are exercised by the push run itself; the other workflows only run on their
events, so actionlint plus a successful `ci.yml` run is the practical bar).

## Test plan

No unit tests: YAML refs. The check is actionlint plus a green CI run.

## Done criteria

- [ ] No `uses:` in `.github/workflows/` points at a mutable tag.
- [ ] actionlint exits 0.
- [ ] CI green on the branch.
- [ ] Only workflow files modified; `plans/README.md` row updated.

## STOP conditions

- `gh api` cannot resolve a tag (network or auth), so a SHA would have to be guessed.
- actionlint reports a problem after the rewrite that it did not report before.

## Maintenance notes

- Tag pins now age silently: the version comment is the only cue. A future pass (or Dependabot/Renovate) must bump SHA and comment together.
