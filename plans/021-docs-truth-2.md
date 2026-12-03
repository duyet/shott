# Plan 021: The docs, the site and AGENTS.md say what v0.1.13 and the workflows do

> **Executor instructions**: Follow this plan step by step. Run every verification and confirm the expected
> result before the next step. If anything in "STOP conditions" occurs, stop and report. Do not improvise.
> The swarm manager maintains `plans/README.md`; report your result to the manager.
>
> **Drift check (run first)**: `git diff --stat bc7bbed..HEAD -- docs site README.md THIRD_PARTY_NOTICES.md AGENTS.md design/mockups`
> If an in-scope file changed since this plan was written, compare the "Current state" excerpts with the live
> code first. A mismatch is a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none (step 5 waits for plans 013, 014 and 019)
- **Category**: docs
- **Planned at**: commit `bc7bbed`, 2026-12-04
- **Worker**: W5 (infra and docs)

## Why this matters

The repo is public and the privacy page is a promise. The analytics table misses an event and a property the app
sends. The TestFlight guide names four secrets and a three-hour schedule that the workflows do not have. Agents
read these files as truth and act on them.

## Current state

- `App/Analytics/Analytics.swift:86` sends `open_failed` with `source`. `:78` and `:96` add `taps` to `exported` and `editor_closed`.
  `docs/analytics.md:7-20` lists 12 events; `open_failed` and `taps` are not in it (`grep -n "open_failed\|taps" docs/analytics.md site/src/pages/privacy.tsx` prints nothing).
- `docs/testflight.md:9` says "The four repository secrets are already set: `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64`". `.github/workflows/testflight.yml:45-51` reads six names; the two extra are `IOS_DIST_P12` and `IOS_DIST_P12_PASSWORD` (a signing certificate and its password; names only, never values).
- `docs/testflight.md:3` says no signing files are used and Xcode creates everything itself. The workflow imports a distribution certificate from those two secrets. Read `testflight.yml` in full and describe what it does.
- `docs/testflight.md:37` says "`feedback.yml` runs every three hours". `.github/workflows/feedback.yml` has only `on: workflow_dispatch`; its header says the Herdr desk starts it.
- `AGENTS.md` says the wallpapers are "generated art the owner chose (prompts in `design/wallpapers/prompts.md`)". Compare `THIRD_PARTY_NOTICES.md:3-9` with that and make the notices match AGENTS.md.
- `design/mockups/build.py` still draws the old app (the audit cites glass at line 49, an "Edit latest" card at 141-151 and 220-227, always-dark editor at 342). AGENTS.md says "`design/mockups/build.py` regenerates the target screens".

## Commands you will need

There is no Mac and no local Swift compiler. GitHub Actions is the compiler. Do not try `swift build`.

| Purpose | Command | Expected on success |
|---|---|---|
| Rule check | `scripts/check-rules.sh` | prints `rules ok` |
| Compile, unit and UI tests | `gh workflow run ci.yml --ref <ref>`, then `scripts/ci-watch.sh <run-id>` | exit 0 (every job green) |
| Read failed assertions | `gh run view <run-id> --log | grep -n "error:"` | the failing lines |
| Style | CI runs `swift-format`; on failure apply `swift-format.patch` from the run's artifact | CI lint job green |

macOS runners are scarce. Batch your steps into one CI run. Ask the manager before dispatching more than two runs.

This plan changes no Swift. It needs no macOS run: `**/*.md`, `docs/**`, `site/**` and `design/**` are in CI's `paths-ignore`.

## Scope

**In scope**: `docs/analytics.md`, `docs/testflight.md`, `docs/launch/` text files, `site/src/pages/`, `README.md`, `THIRD_PARTY_NOTICES.md`, `AGENTS.md`, `.claude/skills/shott-health/SKILL.md`, `docs/herdr-desk/ship.md`.

**Out of scope**: every image under `docs/launch` and `site/public/screens` (`screens.yml` writes them), the README's Shottr paragraph (owner decision A13), `CHANGELOG.md` (release-please writes it), the site favicons and the icon, `design/mockups/build.py` itself (owner decides: delete or redraw; only report).

## Git workflow

- The swarm works on `main` in the shared checkout. Touch only your in-scope files. Take the git lock the manager names (`flock`) around every git command.
- Semantic commits, simple English. Example from this repo: `fix(backdrop): build the swatch row before the scroll reader`.
- Do not push, tag or release unless the manager told you to. Never force-push `main`. No PRs.

## Steps

1. **Analytics table.** Add an `open_failed` row (`source`; "Where opening an image fails") and add `taps` to the `exported` and `editor_closed` rows in `docs/analytics.md`. Read `Analytics.swift:40-110` and make every event and property in the table match the code. Then make `site/src/pages/privacy.tsx` consistent with the same list in plain words (it must not promise less than the app sends).
2. **TestFlight guide.** Fix lines 3, 9 and 37 of `docs/testflight.md` as described above.
3. **Notices.** Align `THIRD_PARTY_NOTICES.md` with AGENTS.md on where the wallpapers come from.
4. **Stale mentions.** Run `git grep -n -i "edit latest\|liquid glass\|floating action" -- README.md docs site/src .claude/skills AGENTS.md`. Each hit that describes the current app as having an Edit latest card, glass or a floating action is wrong: v0.1.13 removed Edit latest (commit `d8ecf87`), and the UI rules ban glass. Fix the sentence. Leave hits that say these things are gone or banned.
5. **After 013, 014 and 019 land** (ask the manager): in `AGENTS.md` "UI rules", extend the redaction paragraph with "One finger draws, moves and resizes at any zoom; two fingers pan. The bar has a handle and can be dragged out of the way." and in the Settings sentence note that Clear recent edits also removes picked backdrop photos. Update `docs/launch/app-store.md` and the site copy where they describe Clear. Then deploy the site the way AGENTS.md says (`site.yml` on push to main).

**Verify**: `grep -n "open_failed" docs/analytics.md` matches; `grep -n "four repository secrets\|every three hours" docs/testflight.md` prints nothing; if `site/` has a build script (`cat site/package.json`), run its typecheck or build once and expect exit 0 (check `MemAvailable` first: the host is shared).

## Done criteria

- [ ] The three greps above give the stated results
- [ ] No image file changed (`git status --short | grep -E "\.(png|jpg|svg|ico)$"` prints nothing)
- [ ] Only in-scope files changed

## STOP conditions

- The code at the locations in "Current state" does not match the excerpts.
- A verification fails twice after a reasonable fix attempt.
- The fix needs a file outside the in-scope list (another worker owns it). Report the exact change you need.
- The privacy page would need a legal judgment (for example a new data category). Report the sentence and stop on that file.

## Maintenance notes

- Needs the owner: `design/mockups/build.py` (delete, or redraw to the current app), the consent card wording (round 2 A16), the README's Shottr paragraph (A13).
- A test that ties the event list in code to `docs/analytics.md` does not exist. If drift returns, add a check to `scripts/launch_copy_check.py`.
