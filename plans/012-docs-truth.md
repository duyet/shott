# Plan 012: The README, the release comments and the launch posts say what the app and the workflow do today

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- README.md .github/workflows/release-please.yml .github/release-please-config.json docs/launch/posts.md docs/launch/README.md`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: docs
- **Planned at**: commit `69949d2` (main), 2026-12-03

## Why this matters

Three docs now say things that are false, and each one misleads a different reader:

1. **README** (the public repo's front page): it tells users to tap **Latest screenshot**; the button is **Edit latest**, and since the Home redesign (`265776b`) it is the wide top card. The Home capture's alt text says "the four tiles". The privacy line names the wrong button too, while the privacy page (`site/src/pages/privacy.tsx:13`) and App Store notes (`docs/launch/app-store.md:100`) say Edit latest.
2. **Release rule**: README step 3, the `release-please.yml` header comment and the release PR footer all say only a person merges the release PR. AGENTS.md (the rule agents follow) says "The operator allows agents to merge any PR, including `chore(main): release 0.1.x`". An agent reading the comment refuses a merge it was asked to do; a person reading AGENTS.md wonders which is true.
3. **Launch posts** (`docs/launch/posts.md`): written against `4b60201`, they say Redact, Text, QR and the share sheet edit are "coming soon" or "SOON". All of them shipped (`docs/launch/testflight.md`, `docs/launch/app-store.md`). Posting them as written undersells the app; the file itself says to update the "what works" lines first.

## Current state

- `README.md`:
  - `:16` `<img src="docs/launch/readme/home.png" width="24%" alt="Home, with the four tiles that open an image">`
  - `:19` `<img src="docs/launch/readme/redact.png" width="24%" alt="The Redact panel, with Pixelate, Erase and Text only">` — check the current capture (`docs/launch/readme/redact.png`, open it) before rewording; the panel today offers blur, pixelate, solid and erase, and Text or Area (AGENTS.md, "A redaction has a style").
  - `:30` `- **Open.** Tap **Latest screenshot** on Home. You can also pick a photo, open a file, or paste an image.`
  - `:59` `3. A person merges that pull request. The merge creates the tag \`v0.1.x\`.`
  - `:68` `Shott asks for access to your photos only when you tap **Latest screenshot**. ...`
- `.github/workflows/release-please.yml:3-7`:
  ```yaml
  # feat and fix commits on main open one pull request:
  # chore(main): release 0.1.x. always-bump-patch keeps the line on 0.1.
  # A person merges it. This job then tags v0.1.x and dispatches TestFlight.
  # The tag push does not start TestFlight by itself: GITHUB_TOKEN events do not
  # start other workflows. Do not merge the release pull request from CI.
  ```
  Keep "Do not merge the release pull request from CI": that is about automation inside Actions, which AGENTS.md does not change.
- `.github/release-please-config.json:7` `"pull-request-footer": "Merging this pull request creates the v0.1.x tag and uploads that build to TestFlight. Only a person merges it."`
- AGENTS.md (the rule): "The operator allows agents to merge any PR, including `chore(main): release 0.1.x`. Merging the release PR creates the tag and uploads the build to TestFlight."
- `docs/launch/posts.md`: `:7` (pinned to `4b60201`, "Redact, Text and QR are called coming soon"), `:56`, `:96`, `:144`, `:174`, `:204`, `:239-241` — every "coming next", "SOON", "not in the app yet", "Editing from the share sheet is also not there yet". Fields use `### Name (limit N)` + a `text` block + `Count: N/M` (checked by `scripts/launch_copy_check.py`).
- `docs/launch/README.md:3` "Written against `main` at `4b60201`."
- Source of truth for what works: `docs/launch/testflight.md` ("What to Test"), `docs/launch/app-store.md` (description and feature table), and AGENTS.md. Do not claim anything that is not in those.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Check launch copy | `python3 scripts/launch_copy_check.py` | exit 0 |
| Fix counts | `python3 scripts/launch_copy_check.py --fix` | rewrites `Count:` lines, then checks |
| Validate JSON | `python3 -m json.tool .github/release-please-config.json > /dev/null` | exit 0 |
| Lint workflows | `docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color` | exit 0 |
| Stale words | `grep -nE "Latest screenshot\|A person merges\|Only a person\|SOON\|coming soon\|coming next\|not in the app yet\|4b60201" README.md .github/workflows/release-please.yml .github/release-please-config.json docs/launch/posts.md docs/launch/README.md` | no output |

No macOS CI run is needed: no Swift changes. A push to main that touches a workflow file still triggers CI there; that is expected.

## Scope

**In scope**: the five files above.

**Out of scope**: the site copy (already correct), `docs/launch/app-store.md` and `testflight.md` (they are the source of truth), the Shottr paragraph in the README (round 2 A13: an owner decision), the release workflow logic.

## Git workflow

- Branch: `advisor/012-docs-truth`.
- Commits: `docs(readme): name the Edit latest card and say who merges the release`, `docs(launch): say what the beta does today`. End each commit message with the attribution lines your operator requires.
- Push only this branch. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.

## Steps

### Step 0: Branch from current main

```bash
git fetch origin
git switch -c advisor/012-docs-truth origin/main
```

**Verify**: `git log -1 --format=%s` prints the latest main commit subject, and the drift check above printed nothing.

### Step 1: README

- `:30` and `:68`: **Latest screenshot** → **Edit latest**. In `:30` say it is the wide card at the top of Home (Paste takes its place while an image is on the clipboard), matching AGENTS.md's Home rule.
- `:16` alt: describe today's Home capture (open `docs/launch/readme/home.png` to see it): the Edit latest card, Photos and Files, and Recent.
- `:19` alt: describe what `docs/launch/readme/redact.png` shows; do not list styles it does not show.
- `:59`: "The owner, or an agent the owner asks, merges that pull request." (Same meaning as AGENTS.md.)

**Verify**: `grep -n "Latest screenshot\|A person merges" README.md` → no output.

### Step 2: Release comments

- `release-please.yml:5`: "The owner, or an agent the owner asks, merges it. This job then tags v0.1.x and dispatches TestFlight." Keep the other lines.
- `release-please-config.json:7` footer: "Merging this pull request creates the v0.1.x tag and uploads that build to TestFlight. Merge it only when you mean to ship."

**Verify**: JSON check exit 0; actionlint exit 0.

### Step 3: Launch posts

Rewrite each "what works" sentence against the source of truth: open the latest screenshot, Paste, Photos, Files; a backdrop (solid, gradient, mesh, wallpaper, your own photo); crop; hide private details automatically on open; draw boxes that blur, pixelate, fill or erase text or an area; copy text and read QR codes with the Text tool; Edit in Shott from the share sheet; Shortcuts action; copy a full-resolution PNG. Remove every "coming soon", "SOON", "next" and "not there yet" claim. Keep each post's voice and length; stay under each field's limit. Replace the pin in `posts.md:7` and `docs/launch/README.md:3` with the commit you are writing against (`git rev-parse --short origin/main`) and drop the "called coming soon" sentence.

**Verify**: `python3 scripts/launch_copy_check.py --fix` then `python3 scripts/launch_copy_check.py` → exit 0; the stale-words grep → no output.

## Test plan

Docs only. The copy checker and the stale-words grep are the tests. Read each changed post once against `docs/launch/testflight.md`: every feature it names must be in that file or in `app-store.md`.

## Done criteria

- [ ] Stale-words grep → no output
- [ ] `python3 scripts/launch_copy_check.py` exit 0
- [ ] JSON and actionlint checks exit 0
- [ ] `git diff --name-only origin/main` lists only the five in-scope files
- [ ] `plans/README.md` row 012 updated

## STOP conditions

- An excerpt does not match the live file (drift).
- The copy checker fails on a field you did not touch: report it; do not fix other fields.
- A post's claim cannot be backed by `testflight.md` or `app-store.md`: leave the claim out and say so in the report.

## Maintenance notes

- When a release adds or renames a user-facing feature, grep README and `docs/launch/posts.md` for the old name in the same change.
- AGENTS.md is the source for workflow rules; comments in workflows should point to it rather than restate who may merge.
