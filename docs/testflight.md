# Ship Shott to TestFlight

CI uploads TestFlight builds. The archive is unsigned. A Signing step (`.github/scripts/ci-signing.mjs`) imports the team's Apple Distribution certificate from two repository secrets into a temporary keychain and fetches the App Store profiles through an App Store Connect API key. The export step then signs with them, and the keychain and key are deleted at the end. No signing files go in the repo. An earlier signed archive step made a new development certificate on every run until the account reached Apple's limit.

## One-time steps (you)

1. In App Store Connect, Apps, New App: platform iOS, name **Shott**, bundle ID `oneni.shott.app` (register it under Identifiers first if it is not listed), any SKU. The API cannot create app records.

The share sheet extension "Edit in Shott" has its own App ID, `oneni.shott.app.action`. Do not register it by hand: Xcode signing creates the App ID and its profile on the first archive, through the API key. Both targets carry the App Group `group.oneni.shott.app`; the same signing step registers it for both App IDs.
2. In the app's TestFlight tab, create an **Internal Testing** group and add yourself.
3. The six repository secrets are already set: `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64`, `IOS_DIST_P12` and `IOS_DIST_P12_PASSWORD` (the distribution certificate and its password). Check with `gh secret list`.

## Shipping a build

release-please reads semantic commits on `main` and opens one pull request, `chore(main): release 0.1.x`. `feat` and `fix` each move the patch number, so the line stays `0.1.x`.

Merging that pull request is a manual step: CI never does it. The merge creates the tag `v0.1.x`, and the release-please job starts the TestFlight workflow for it. A person can also push a tag by hand (`git tag v0.1.5 && git push origin v0.1.5`). Any `vX.Y.Z` tag uploads. Other refs are refused. The `gate` job also waits (up to 100 minutes) for the `ci.yml` run on the newest commit at or before the tag (20 at most) and refuses the upload unless that run succeeded.

The workflow archives unsigned (`CODE_SIGNING_ALLOWED=NO`); the Signing step signs the export, as the top of this page describes. It uploads to App Store Connect, waits until Apple marks the build valid, writes What to Test from the changelog, and adds the build to the internal group. When an external group (the public beta) exists, it adds the build there too and submits it for Beta App Review. The build number is the workflow run number. dSYMs are kept as an artifact for 30 days. XcodeGen is a pinned download, not `brew install`. SwiftPM checkouts are cached in `SourcePackages`, keyed on the OS, `newest` and `project.yml`, and the archive builds from that directory.

## Notifications

When the workflow ends (uploaded, failed or skipped), it comments on the pinned issue **TestFlight builds** (label `release`) and mentions the repo owner. GitHub then sends a push or email. The comment has the version, build number, commit, status, run link and the changelog section. The release notes and the release PR get the same status as before.

Once the build is added to the internal group, Apple's own push reaches internal testers' TestFlight app. That one comes from Apple, not from this repo.

To retry an existing tag:

```bash
gh workflow run testflight.yml --ref v0.1.1
```

Then install the TestFlight app on the iPhone, sign in with the same Apple ID, and install Shott.

## How CI runs

- `ci.yml` caches the SwiftPM checkouts (`SourcePackages`, keyed on the Xcode and `project.yml`; the tests, the device build and the archive all use the newest released Xcode 27 or later, on the `xcode-27` runner) and the XcodeGen binary. The iPad simulator boots only after the iPhone tests: booting it alongside made the iPhone boot take 19 minutes and the UI tests a third slower. A failed run still saves the package cache. Each run's summary has Build timing and App size sections.
- The slow perf tests that only print numbers (`RenderABPerfTests`, `RenderPipelinePerfTests`, `SensitivePerfTests.theScanAgainstCheaperAsks`) are skipped in the everyday unit run. `gh workflow run ci.yml --ref main -f perf=true` runs them (it sets `TEST_RUNNER_SHOTT_PERF=1`) and the Perf report step lists their lines.
- The release PR is opened by `github-actions[bot]`, so its own `pull_request` run waits as `action_required` for approval. `release-please.yml` dispatches `ci.yml` on the PR branch instead. To get the normal PR run too, set Settings > Actions > General > "Approval for running fork pull request workflows" to the least strict option, or give release-please a PAT or GitHub App token (not done).

## Tester feedback

- `.github/workflows/feedback.yml` runs every 6 hours and when started (`workflow_dispatch`) by the Herdr desk or by hand. It skips without the `ASC_*` secrets. It opens one issue labelled `testflight-feedback` per new TestFlight screenshot or crash submission. Emails and phone numbers in the comment are masked; the tester's email and the screenshots stay in App Store Connect.
- The Herdr desk (`.herdr-desk.json`) works the issues. `desk:github-issues` runs hourly and fixes one issue per run in a child worktree (`docs/herdr-desk/issue-fix.md`, which follows `.claude/skills/shott-health/SKILL.md`). `local:ship` runs every two hours: it lands or closes open PRs, merges the release PR when fixes are waiting and main is green, then checks TestFlight, the App Store listing and the site (`docs/herdr-desk/ship.md`). `local:improve` runs nightly: it reads crash events and recent `Lesson:` lines and adds a check (`docs/herdr-desk/improve.md`). Unclear requests get `needs-owner` and wait for you. Run state is in the git-ignored `.herdr-desk/`.
- To read the full feedback with screenshots locally: `uv run -q --with pyjwt --with cryptography python scripts/asc_feedback.py` with the `ASC_*` variables set. It writes the git-ignored `feedback/` folder.
