# Task: nightly self-improvement

One pass a night that makes the next bug less likely. One small, verified change at most. Land it per AGENTS.md
(branch CI, `scripts/ci-watch.sh <run-id>` exits 0, then `git push origin HEAD:main`). The boundaries of
`issue-fix.md` apply here too, except that this job may add a test, a CI step or a script.

## 1. Crashes

Follow step 1 of `.claude/skills/shott-health/SKILL.md` for crashes: query PostHog for `crash_reported` events over the
last 14 days and open one `crash` issue per new signature. `docs/analytics.md` has the queries. If PostHog times out,
write "crash signal unavailable". Three nights in a row unavailable: open one `needs-owner` issue that says so.

## 2. Lessons

`gh issue list --state closed --search "Lesson:" --limit 50` and read the `Lesson:` lines from the last 7 days. When two
issues share a class of problem and no check catches it yet, add one: a unit test over every case, a UI test, a CI step
or a script. One check per night.

## 3. Desk health

Read `log.md` of `issue-fix` and `ship` under `.herdr-desk/runs/` for the last day (one line per pass). A job whose
last two lines are `fail`, or `skip` for the same reason, gets an issue labelled `bug` with those lines.

- An open issue labelled `autofix` for over 24 hours with no commit on `main` that names it: the fix did not land.
  Comment what the run reported, remove `autofix` and add `needs-owner`.
- An issue that waited on `needs-owner` for 7 days gets one comment listing what is still needed.

## End

Write `summary.md` in `{{runDir}}`: crash signatures and counts, the check added (commit and CI run) or why none,
desk problems found.
