---
name: verify-shott
description: Drive the real Shott iOS app (iPhone and iPad simulators on GitHub Actions, there is no Mac) through XCUITest and capture proof that a feature works. Use after changing the editor, Home, the share extension or any user-facing behaviour, before landing on main, or when asked to verify, prove, screenshot or reproduce something in the app.
---

# Verify Shott

Shott is a SwiftUI app for iPhone and iPad (`oneni.shott.app`). This machine has no Mac and no simulator, so the only
real app is the one GitHub Actions builds and drives: `ci.yml` builds once, then runs XCUITest (`UITests/`) on an
iPhone simulator and `IPadTests` on an iPad. You drive the app by writing or picking a UI test, and you read the
result from the run's captures. Read `AGENTS.md` first; its UI rules describe what correct looks like.

Helper: `.claude/skills/verify-shott/verify.sh` (run from the repo root). Feature recipes: `features/README.md`.

## Launch

1. Put the change on a branch and push it (`git push -u origin <branch>`). Never launch on `main` or a tag.
2. Drive one feature (about 15 to 25 minutes: build, then one class):
   `.claude/skills/verify-shott/verify.sh launch <branch> ShottUITests/ArrowFlowTests`
   It prints the run id. `only` takes `ShottUITests/<Class>`, `ShottUITests/<Class>/<testMethod>` or
   `ShottKitTests/<Suite>`; it skips the other tests, the iPad step (unless the class is `IPadTests`) and the device
   build. The whole suite (over an hour): `verify.sh launch <branch>` with no `only`. Extras exist only on a full
   dispatch: `gh workflow run ci.yml --ref <branch> -f perf=true` (perf prints), `-f film=true` (launch film).
3. Ready means the job reached the test step: `verify.sh doctor <id>` lists `build-test: in_progress` and the
   build step done. A run waits for a macOS runner first; the helper warns when 3 or more macOS runs are in flight.
   Keep it at 3 at most: a 4th queues for up to an hour and can be cancelled for capacity.
4. Wait with one call, never a polling loop: `verify.sh wait <id>` (it is `scripts/ci-watch.sh`: reruns a run
   cancelled for capacity up to 3 times, stops with exit 3 when a newer run on the branch superseded it, exits 0
   only when every job passed). In Claude Code start it without awaiting it, with a long timeout, and let its
   completion wake you.

Each test launches its own fresh app: `app.launchArguments = ["-fixture", "-uitest", ...]`. `-uitest` turns
animations off and resets defaults; `-fixture` opens a synthetic 1179x2556 chat screenshot (`App/Home/SampleScreenshot.swift`);
`-fixturePrivate` adds an email line that opens already hidden; `-fixturePhoto`, `-fixtureSeveral` (several
screenshots), `-dockAtRest`, `-appearance light|dark`. The share extension test needs a photo in Photos, which CI adds
with `simctl addmedia`. So every run starts from an empty data dir; there is no shared instance to protect.

## Doctor

`verify.sh doctor <run-id>` (read-only) prints the workflow, branch, the commit the run tests and whether the
branch has moved past it (`STALE` means its result says nothing about the branch tip), status and each job. Run it
first whenever a result looks wrong. A job `cancelled` with no runner name is capacity: `gh run rerun <id> --failed`.
A run cancelled because a newer run on the same branch started must not be rerun.

## Drive

Write the journey as an XCUITest in `UITests/` (or extend the feature's class), using stable handles, never
coordinates on controls:
- Accessibility identifiers: `tool.backdrop|draw|arrow|text|redact|crop` (value reads "In use" when the edit uses
  it; assert the value, not the label), `export.copy`, `editor.undo`, `editor.more`, `editor.tray`,
  `home.photos`, `home.paste`, `home.openFile`, `recent.0`, plus each feature's own (see `features/`).
- Helpers in `UITests/XCUIElement+Wait.swift`: `app.openTool("arrow")`, `app.closeTool(...)`, the tray reveal and
  swatch helpers, and `waitUntilSelected` style waits. Never a fixed `sleep`: the accessibility tree lags on a
  loaded runner, so wait on the state you assert.
- Coordinates are fine only on the picture itself: drags in `surface.frame` with normalized vectors, as
  `ArrowFlowTests.drag` does.
Then `verify.sh launch <branch> ShottUITests/<YourClass>`.

## Evidence

`verify.sh evidence <run-id>` downloads into `~/.cache/shott-verify/<run-id>/` (override with `SHOTT_VERIFY_DIR`):
- `ui-screenshots/*.png`: every `XCTAttachment` the tests kept, named by the test (`attachScreenshot("1 Arrow panel dark", app)`).
  Open them with the Read tool and look: a passing test whose capture shows the wrong screen proves nothing.
- `TestResults/*.xcresult`: the full result bundles (7 days on GitHub, kept here for good).
- `summary.txt`: the run, the commit, and from each result bundle's `database.sqlite3` every test with each attempt's
  result (`Failure,Success` passed only on retry) and every issue a test raised. The CI log keeps only the last 120
  lines of a test step, so never read pass/fail from it. Needs `sqlite3`.

Proof standards: drive the user's path (taps on the real controls a user sees, not setters or test-only hooks);
capture before and after the action, not only the end; assert the side effect too (`editor.undo` enabled after an
edit, the `tool.*` value "In use", Recent's `recent.0` after Copy, the toast); check light and dark when the
feature draws anything. A test that passed only on retry is a flake to report, not a pass. CI retries every failed
UI test once, so a test failing twice is real.

## Cleanup

`verify.sh cleanup <run-id>` cancels the run only if it is still going, was dispatched by this user and is a
`workflow_dispatch`; it never touches runs others started and never deletes evidence. Delete a scratch branch you
pushed only for verification: `git push origin --delete <branch>`. The simulators live and die with the CI runner, so
there is nothing local to kill.

## Gotchas

- An accessibility container's frame is the union of its children (scroll padding included): measure the row of
  controls that spans the card, with `accuracy` of a few points, not the container.
- A swipe that starts on a slider drags the slider: reveal tray rows from the tray's leading edge.
- The keyboard's first-run "slide to type" tip steals focus; CI marks it seen, and tests tap `Continue` if it shows.
- The simulator keeps its orientation between tests: a test that turns the phone turns it back in `tearDown`.
- Photos' grid tiles report "not hittable": tap by normalized coordinate in the share extension test.
- iPad captures must be named "iPad ...", landscape ones "Landscape ...", or `scripts/appstore_screens.py` takes them
  for the iPhone App Store slides.
- Runner timeouts: the UI step has 50 minutes, the iPad step 15, the job 90. A full run that dies at the limit is a
  slow suite, not a failing test.
- swift-format and actionlint run in the `lint` job; a format failure leaves `swift-format-patch` (`git apply`).
