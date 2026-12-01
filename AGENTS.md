# Shott

Shott is an iPhone app that beautifies and redacts screenshots. It uses Swift 6, iOS 26, SwiftUI, and Apple frameworks only. Bundle ID: `oneni.shott.app`.

## Build and ship

- The dev machine has no Mac. GitHub Actions is the compiler. Run CI on a branch with `gh workflow run ci.yml --ref <branch>` and read the run. CI also runs `swift-format` (`.swift-format`) and `actionlint`. Fix style with `scripts/swift-format.sh fix` (needs Docker), or apply `swift-format.patch` from the failed run's artifact.
- `project.yml` generates the Xcode project (`xcodegen generate`). Never commit `*.xcodeproj`.
- Ship directly to `main`. Do not open PRs. Run CI on your branch (`gh workflow run ci.yml --ref <branch>`), rebase on `origin/main`, then push with `git push origin HEAD:main`. Never force-push `main`.
- To ship a build, merge the open `chore(main): release 0.1.x` PR. That PR is the only one release-please opens. Merging it tags `v0.1.x` and uploads the build to TestFlight.
- Use semantic commits (`feat(scope):`, `fix(scope):`, `ci:`, `docs:`). release-please builds `CHANGELOG.md` from `feat` and `fix`.
- The operator allows agents to merge any PR, including `chore(main): release 0.1.x`. Merging the release PR creates the tag and uploads the build to TestFlight. A `vX.Y.Z` tag pushed by hand uploads too. Every upload result is commented on the pinned "TestFlight builds" issue, mentioning the owner. See `docs/testflight.md`.
- The repo is public. Never commit secrets, signing files, or `.env` files.

## Architecture rules

- `ShottKit/Document/Models.swift` is the single source of the data shape. Change it first, then its callers.
- `ShotDocument` is a value. Undo is a stack of snapshots that share one `SourceImage`. Never copy pixels per snapshot.
- `Renderer.render(_:maxPixel:)` is the only pipeline. Preview and export both call it, so they cannot drift.
- Redactions burn in only at render time. A text-hide redaction stores its OCR word boxes, so rendering never runs Vision.
- `ShottKit/` holds pure engine code with no SwiftUI state. `App/` holds the UI.
- Zero third-party dependencies. Scripts in `scripts/` generate the wallpapers and the icon. Ship no third-party or Shottr assets.

## UI rules

- Use native iOS 26 Liquid Glass, SF Symbols, Dynamic Type, and light and dark themes. The accent color is `AccentColor`.
- The core loop is open, beautify or redact, then Copy, in 5 taps or fewer. Every new control must serve that loop.
- Ask for Photos read access only when the user taps **Edit latest screenshot**. Saving uses add-only access.
- Keep a planned control visible but disabled until it works. Never hide it.

## Tests

- Unit tests use Swift Testing in `Tests/ShottKitTests/`. Build fixtures in code.
- UI tests launch with `-uitest` (animations off, defaults reset) and `-fixture`, and attach screenshots, so a reviewer can check the UI from the `TestResults` and `ui-screenshots` CI artifacts (7 days). CI retries a failed UI test once.
