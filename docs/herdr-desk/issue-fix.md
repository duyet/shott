# Task: fix one open issue an hour

A scheduled, single-flight pass. Pull new TestFlight feedback into issues, then fix at most one issue in one child
worktree and land it on `main`. The push is the merge (AGENTS.md: no feature PRs).

## Hard boundaries

- AGENTS.md rules apply to every agent here. No Mac: CI on the branch is the build.
- One issue per run, one child. Never force-push main or rewrite history. Do not merge the release PR; `local:ship` does.
- The repo is public. Never copy a tester's email, screenshot or crash log into a commit, issue or comment.
- Remove only the worktree this run created, after its work is on `main` or reported.

## Start

1. Take the lock: `mkdir "{{runDir}}/.lock"`. If it exists and its run is live, record `skipped: already running` and stop.
2. `gh workflow run feedback.yml --ref main`, then `gh run watch <id> --interval 20`. A failed pull is reported; go on.
3. Run `scripts/health.sh`.

## Pick

From "Open issues to work", skip issues labelled `autofix` (already tried) or `needs-owner`, issues assigned to a person,
and issues with a remote `fix/*<n>*` branch pushed in the last 3 hours. Take crashes first, then `testflight-feedback`,
then `bug`, oldest first. None left: record `nothing to fix` and stop. Add `autofix` before spawning.

## Fix

`herdr worktree create` with `--base origin/main`, start the child agent in its root pane, prompt it with `--wait`.
The child's brief: "Fix issue #<n>. Follow steps 2 to 4 of .claude/skills/shott-health/SKILL.md for this one issue."
It triages (fix, duplicate, already fixed, or `needs-owner`), and a fix ships with a regression test and a `Lesson:` line.

## End

Write `summary.md` in `{{runDir}}`: the issue, the outcome (commit and CI run, or the reason it waits), anything blocked.
Release the lock.
