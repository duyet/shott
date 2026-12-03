# Plan 001: Only trusted runs and steps can reach the deploy and App Store secrets

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- .github/workflows/screens.yml .github/workflows/site.yml .github/workflows/feedback.yml .github/workflows/appstore.yml .github/scripts/testflight-notify.sh site/package.json site/package-lock.json`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: security
- **Planned at**: commit `69949d2` (main), 2026-12-03

## Why this matters

The repo is public and its workflows hold write tokens and secrets. Three gaps:

1. `screens.yml` runs after any successful CI run whose head branch is named `main`. A fork can open a pull request from its own branch called `main`. CI runs on `pull_request`, uploads a `ui-screenshots` artifact, and `screens.yml` then downloads that artifact, processes the images, commits them to `main` with `contents: write`, and redeploys the site. Images from a stranger could land on the live site and in the App Store art folder.
2. The Cloudflare token and the App Store Connect key sit in job-level `env`, so every step sees them, including `npm ci`, `npx -y wrangler@latest` and an unpinned `pip install pyjwt cryptography`. A bad release of any of those packages (or any npm transitive dependency's install script) could read the secrets.
3. `testflight-notify.sh` picks the issue to reopen, pin and comment on by title alone, so anyone can create an issue with that title and have the bot reopen and pin it.

After this plan: `screens.yml` acts only on CI runs from pushes to this repo, each secret is visible only to the step that needs it, the tools that run next to secrets are pinned, and the notify script only uses an issue the bot created.

## Current state

- `.github/workflows/screens.yml:6-10,27` — the trigger and the only gate:
  ```yaml
  on:
    workflow_run:
      workflows: [CI]
      types: [completed]
      branches: [main]
  ...
      if: ${{ github.event_name == 'workflow_dispatch' || github.event.workflow_run.conclusion == 'success' }}
  ```
  `branches: [main]` matches the triggering run's head branch *name*, which a fork controls.
- `.github/workflows/screens.yml:49-50,74` — `${{ steps.run.outputs.id }}` is interpolated straight into `run:` scripts:
  ```yaml
        - name: Download the UI captures
          run: gh run download "${{ steps.run.outputs.id }}" -n ui-screenshots -D "$RUNNER_TEMP/ui-shots"
  ...
            git commit -m "docs(screens): refresh captures from CI run ${{ steps.run.outputs.id }}"
  ```
  The value comes from a `workflow_dispatch` input or the event, so it is low risk, but the repo's own pattern (lines 39-41 of the same file) passes values through `env:`. Match it.
- `.github/workflows/screens.yml:52-56` downloads Inter with `curl` and no checksum; `:63` runs `uv run --with pillow --with cairosvg` unpinned.
- `.github/workflows/site.yml:19-39`:
  ```yaml
    deploy:
      runs-on: ubuntu-latest
      env:
        CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
      steps:
        ...
        - name: Build site
          working-directory: site
          run: |
            npm ci
            npm run typecheck
            npm run build
        - name: Deploy to Cloudflare Workers
          if: env.CLOUDFLARE_API_TOKEN != ''
          working-directory: site
          run: npx -y wrangler@latest deploy
        - name: Skipped
          if: env.CLOUDFLARE_API_TOKEN == ''
  ```
  Note the two `if:` conditions read the token from job env. `site/package.json` has `"deploy": "wrangler deploy"` but no `wrangler` in `dependencies` or `devDependencies`.
- `.github/workflows/feedback.yml:21-38` and `.github/workflows/appstore.yml:23-46` both put `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` in job `env` and run `pip install --quiet pyjwt cryptography` before the Python step that uses them. They also use `actions/checkout@v4` and `actions/setup-python@v5`, while every other workflow uses `actions/checkout@v7`.
- `.github/scripts/testflight-notify.sh:25-26`:
  ```bash
  number=$(gh issue list --state all --limit 100 --json number,title,state \
    --jq "[.[] | select(.title == \"$title\")] | sort_by(.state) | reverse | .[0].number // empty")
  ```
  No author filter, and only the last 100 issues are seen. Feedback issues are opened every 3 hours, so the real issue will fall out of the window.
- Secrets: never print, echo or log any secret value. This plan only moves where they are referenced.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Lint workflows | `docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color` | exit 0, no output |
| Lint without Docker | push the branch and run `gh workflow run ci.yml --ref advisor/001-workflow-secrets`; the `actionlint` job must pass | job `actionlint=success` |
| Latest wrangler | `npm view wrangler version` | a version, e.g. `4.x.y` |
| Latest pyjwt / cryptography | `python3 -m pip index versions pyjwt` and `... cryptography` | first version listed |
| Site install | `cd site && npm install -D --save-exact wrangler@<version>` | updates `package.json` and `package-lock.json` |
| Site build | `cd site && npm ci && npm run typecheck && npm run build` | exit 0 |
| Shell check | `bash -n .github/scripts/testflight-notify.sh` | exit 0 |

The macOS `build-test` job is not needed for this plan: nothing here is built into the app. Use the `actionlint` job (or Docker) as the gate. `scripts/ci-watch.sh <run-id>` waits for a run and exits 0 only when every job passed.

## Scope

**In scope** (the only files you should modify):
- `.github/workflows/screens.yml`
- `.github/workflows/site.yml`
- `.github/workflows/feedback.yml`
- `.github/workflows/appstore.yml`
- `.github/scripts/testflight-notify.sh`
- `site/package.json`, `site/package-lock.json` (only the `wrangler` addition)

**Out of scope** (do NOT touch):
- `.github/workflows/testflight.yml` — its secrets feed signing and upload steps with no third-party installs; restructuring it risks the release path for little gain.
- `.github/workflows/ci.yml` — round 2 changes it; another plan (010) edits it.
- Any secret value, repository setting, or the herdr desk files (`.herdr-desk.json`, `docs/herdr-desk/`).
- Upgrading other site dependencies.

## Git workflow

- Branch: `advisor/001-workflow-secrets`.
- Commits: semantic, matching `git log` (for example `ci: run the screens job only for pushes to this repo`). Simple English, no "comprehensive". release-please builds the changelog from `feat` and `fix`. End each commit message with the attribution lines your operator requires.
- Push only this branch, to run CI. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: CI green on the branch, `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.

## Steps

### Step 1: Gate screens.yml on pushes to this repo

Change the job `if:` in `.github/workflows/screens.yml` to:

```yaml
    if: >-
      ${{ github.event_name == 'workflow_dispatch' ||
          (github.event.workflow_run.conclusion == 'success' &&
           github.event.workflow_run.event == 'push' &&
           github.event.workflow_run.head_repository.full_name == github.repository) }}
```

Then pass the run id through `env:` in the two places it is interpolated. In "Download the UI captures" add `env: RUN_ID: ${{ steps.run.outputs.id }}` and use `"$RUN_ID"`. In "Commit and redeploy the site" add the same env and use `$RUN_ID` in the commit message.

Keep the comment at the top of the file accurate: add one line saying runs from pull requests are ignored.

**Verify**: `grep -n "workflow_run.event == 'push'" .github/workflows/screens.yml` → one match; `grep -n 'steps.run.outputs.id' .github/workflows/screens.yml` → every match is on a `RUN_ID:` line under `env:`, none inside a `run:` script.

### Step 2: Pin the screens tools and check the font download

- In "Compose the screens", pin both packages: `uv run --with 'pillow==<x>' --with 'cairosvg==<y>' ...`. Get the versions with `python3 -m pip index versions pillow` / `cairosvg` and use the newest stable of each.
- In "Fetch Inter", after the `curl`, add a checksum check: `echo "<sha256>  $RUNNER_TEMP/inter.zip" | sha256sum -c -`. Compute the hash yourself once: `curl -fsSL https://github.com/rsms/inter/releases/download/v4.1/Inter-4.1.zip | sha256sum`. Put the hash in the workflow with a comment naming the release (`Inter 4.1`).

**Verify**: `grep -n "sha256sum -c" .github/workflows/screens.yml` → one match; `grep -n "pillow==" .github/workflows/screens.yml` → one match.

### Step 3: Install wrangler from the lockfile and give the token only to the deploy step

1. `cd site && npm install -D --save-exact wrangler@<version from npm view>`.
2. In `.github/workflows/site.yml`, remove the job-level `env:` block. Add a first step that only reports whether the secret exists, without exposing it:
   ```yaml
         - name: Check the deploy token
           id: token
           env:
             CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
           run: echo "present=${CLOUDFLARE_API_TOKEN:+yes}" >> "$GITHUB_OUTPUT"
   ```
   The shell expands `${CLOUDFLARE_API_TOKEN:+yes}` to `yes` when the token is set and to nothing otherwise. The token itself is never printed.
3. Deploy step: `if: steps.token.outputs.present == 'yes'`, `env: CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}`, `run: npx wrangler deploy` (no `-y`, no `@latest`: it uses the pinned local copy).
4. Skipped step: `if: steps.token.outputs.present != 'yes'`.

**Verify**: `grep -n "wrangler@latest\|npx -y" .github/workflows/site.yml` → no output; `grep -n '"wrangler"' site/package.json` → one match in `devDependencies`; `cd site && npm ci && npm run typecheck && npm run build` → exit 0.

### Step 4: Scope the App Store Connect key in feedback.yml and appstore.yml

In both files:
1. Move `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` from the job `env` into the `env` of each step that runs a Python script that needs them (`Open issues for new feedback` in feedback.yml; `Metadata` and `Screenshots and art` in appstore.yml). Leave `GH_TOKEN` and `STEPS` where they are.
2. Pin the install: `pip install --quiet 'pyjwt==<x>' 'cryptography==<y>'` with the newest stable versions.
3. Change `actions/checkout@v4` to `actions/checkout@v7` to match the other workflows. Leave `actions/setup-python@v5` unless `gh api repos/actions/setup-python/releases/latest -q .tag_name` shows a newer major; then use that major.

**Verify**: `grep -n "ASC_KEY_P8_BASE64" .github/workflows/feedback.yml .github/workflows/appstore.yml` → every match is inside a step's `env:` block (indented under a `- name:` step, not under `jobs.<id>.env`). `grep -n "pip install" .github/workflows/*.yml` → every match has `==`.

### Step 5: Pick the TestFlight issue by author

In `.github/scripts/testflight-notify.sh`, replace the `gh issue list` call with a search that only finds issues the bot opened:

```bash
number=$(gh issue list --state all --author "app/github-actions" --search "in:title \"$title\"" \
  --limit 20 --json number,title,state \
  --jq "[.[] | select(.title == \"$title\")] | sort_by(.state) | reverse | .[0].number // empty")
```

Keep the rest of the script as is.

**Verify**: `bash -n .github/scripts/testflight-notify.sh` → exit 0. Read-only check that the existing issue is still found (needs `gh` auth, makes no change): `gh issue list --state all --author "app/github-actions" --search 'in:title "TestFlight builds"' --json number,title` → lists the pinned "TestFlight builds" issue. If it lists nothing, STOP (the issue was opened by another account; report its author).

### Step 6: Lint and run CI once

Run actionlint (Docker) or push the branch and dispatch `ci.yml`; wait with `scripts/ci-watch.sh <run-id>`.

**Verify**: actionlint exit 0, or the CI run's `actionlint` and `lint` jobs are `success`. The `build-test` job may run too; it must not fail.

## Test plan

No unit tests: these are workflow files. The checks are actionlint, the grep checks in each step, the site build, and the read-only `gh issue list` check in Step 5.

## Done criteria

- [ ] actionlint exits 0 (locally or as the CI `actionlint` job)
- [ ] `grep -n "workflow_run.event == 'push'" .github/workflows/screens.yml` → 1 match
- [ ] `grep -rn "wrangler@latest\|pip install --quiet pyjwt cryptography$" .github/workflows/` → no output
- [ ] `grep -n "secrets.CLOUDFLARE_API_TOKEN" .github/workflows/site.yml` → only inside step `env:` blocks
- [ ] `cd site && npm ci && npm run build` → exit 0
- [ ] `git diff --name-only origin/main` lists only in-scope files
- [ ] `plans/README.md` row 001 updated

## STOP conditions

- An excerpt above does not match the file (drift).
- The `gh issue list --author "app/github-actions"` check in Step 5 returns no issue.
- `npm install -D wrangler` changes any dependency other than adding `wrangler` and its own transitive packages, or the site build fails afterwards.
- actionlint rejects an expression twice after a fix attempt.

## Maintenance notes

- Any new workflow that reads a secret should put it in step `env`, after installs. Any new `workflow_run` trigger needs the same `event`/`head_repository` gate as `screens.yml`.
- When bumping wrangler, pyjwt, cryptography, pillow or cairosvg, change the pinned versions on purpose; screenshot output can shift with pillow and cairosvg.
- Deferred: `testflight.yml` keeps its job-level secrets (signing steps, no third-party installs). Revisit if a third-party tool is ever added to that job.
