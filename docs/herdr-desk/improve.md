# Task: nightly self-improvement

One pass a night that makes the next bug less likely. Small, verified changes only. Land them per AGENTS.md
(branch CI, then `git push origin HEAD:main`).

## 1. Crashes

Follow step 1 of `.claude/skills/shott-health/SKILL.md` for crashes: query PostHog for `crash_reported` events over the
last 14 days and open one `crash` issue per new signature. If PostHog times out, write "crash signal unavailable".

## 2. Lessons

`gh issue list --state closed --search "Lesson:" --limit 50` and read the `Lesson:` lines from the last 7 days. When two
issues share a class of problem and no check catches it yet, add one: a unit test over every case, a UI test, a CI step
or a script. One check per night.

## 3. Desk health

Read the last `summary.md` of `issue-fix` and `ship` under `.herdr-desk/runs/`. A job that failed or skipped twice in a
row gets an issue labelled `bug` with the evidence. An issue that waited on `needs-owner` for 7 days gets one comment
listing what is still needed.

## End

Write `summary.md` in `{{runDir}}`: crash signatures and counts, the check added (commit and CI run) or why none,
desk problems found.
