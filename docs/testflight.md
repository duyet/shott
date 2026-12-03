# Ship Shott to TestFlight

CI uploads TestFlight builds. The archive is unsigned. The export step signs it for the App Store through an App Store Connect API key, and Xcode creates the App ID and profile itself, so no signing files go in the repo. An earlier signed archive step made a new development certificate on every run until the account reached Apple's limit.

## One-time steps (you)

1. In App Store Connect, Apps, New App: platform iOS, name **Shott**, bundle ID `oneni.shott.app` (register it under Identifiers first if it is not listed), any SKU. The API cannot create app records.

The share sheet extension "Edit in Shott" has its own App ID, `oneni.shott.app.action`. Do not register it by hand: Xcode signing creates the App ID and its profile on the first archive, through the API key. Both targets carry the App Group `group.oneni.shott.app`; the same signing step registers it for both App IDs.
2. In the app's TestFlight tab, create an **Internal Testing** group and add yourself.
3. The four repository secrets are already set: `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64`. Check with `gh secret list`.

## Shipping a build

release-please reads semantic commits on `main` and opens one pull request, `chore(main): release 0.1.x`. `feat` and `fix` each move the patch number, so the line stays `0.1.x`.

Merging that pull request is a manual step: CI never does it. The merge creates the tag `v0.1.x`, and the release-please job starts the TestFlight workflow for it. A person can also push a tag by hand (`git tag v0.1.5 && git push origin v0.1.5`). Any `vX.Y.Z` tag uploads. Other refs are refused.

The workflow archives with automatic signing, uploads to App Store Connect, waits until Apple marks the build valid, writes What to Test from the changelog, and adds the build to the internal group. When an external group (the public beta) exists, it adds the build there too and submits it for Beta App Review. The build number is the workflow run number. dSYMs are kept as an artifact for 30 days. XcodeGen is a pinned download, not `brew install`. The archive has no cache: GitHub scopes caches to a ref, so a new tag would never hit one.

## Notifications

When the workflow ends (uploaded, failed or skipped), it comments on the pinned issue **TestFlight builds** (label `release`) and mentions the repo owner. GitHub then sends a push or email. The comment has the version, build number, commit, status, run link and the changelog section. The release notes and the release PR get the same status as before.

Once the build is added to the internal group, Apple's own push reaches internal testers' TestFlight app. That one comes from Apple, not from this repo.

To retry an existing tag:

```bash
gh workflow run testflight.yml --ref v0.1.1
```

Then install the TestFlight app on the iPhone, sign in with the same Apple ID, and install Shott.

## Tester feedback

- `.github/workflows/feedback.yml` runs every three hours. It opens one issue labelled `testflight-feedback` per new TestFlight screenshot or crash submission. Emails and phone numbers in the comment are masked; the tester's email and the screenshots stay in App Store Connect.
- `scripts/feedback-agent.sh` runs from cron on the dev machine (`47 */3 * * *`). When feedback, crash or bug issues are open, a headless Claude Code run follows `.claude/skills/shott-health/SKILL.md`: it reads `scripts/health.sh` and PostHog crash events, fixes each issue per AGENTS.md with a regression test (branch CI, then `git push origin HEAD:main`), closes it, and merges the green release PR. Unclear requests get `needs-owner` and wait for you. It works in its own clone (`~/.local/share/shott-autopilot`) and logs to `~/.local/logs/shott/`.
- To read the full feedback with screenshots locally: `uv run -q --with pyjwt --with cryptography python scripts/asc_feedback.py` with the `ASC_*` variables set. It writes the git-ignored `feedback/` folder.
