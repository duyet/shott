# Task: merge, release, deploy

A scheduled, single-flight pass that keeps `main` shipped. The operator allows this job to merge every PR here,
the release PR included (AGENTS.md). Never arm `--auto`; merge only what is green now.

## Start

Take the lock `mkdir "{{runDir}}/.lock"`; if a live run holds it, record `skipped` and stop. Run `scripts/health.sh`.

## 1. Open PRs

`gh pr list --state open`. For each PR that is not the release PR:

- Checks green and the change is in scope (dependency bump, bot fix, docs): `gh pr merge <n> --squash`.
- Red: read the failure. Fix it on the PR branch when the fix is small, else comment why and leave it.
- A feature PR: AGENTS.md lands work on `main` directly. Check out the branch, rebase on `origin/main`, run branch CI
  (`scripts/ci-watch.sh`), push `HEAD:main`, close the PR with the commit.

## 2. Release

Cut a release when all hold:

- the open `chore(main): release 0.1.x` PR lists at least one `feat` or `fix`,
- the latest CI run on `main` succeeded,
- no TestFlight run is in progress.

Then `gh pr merge <n> --squash`. Watch the `TestFlight` run (`scripts/ci-watch.sh`). A run cancelled for lack of a
runner is rerun with `gh run rerun <id> --failed`. A real failure: read the log, fix on `main` if it is ours, report it.

After a successful upload, push the listing: `gh workflow run appstore.yml --ref main` and watch it.

## 3. Deploy

- `site.yml` and `screens.yml` on `main`: the last run of each succeeded. Rerun a failed one once.
- `curl -fsS -o /dev/null -w '%{http_code}' https://shott.duyet.net` returns 200. Not 200 after a rerun: report it.

## End

Write `summary.md` in `{{runDir}}`: PRs merged or closed, the release (version, TestFlight result), deploy checks.
Release the lock.
