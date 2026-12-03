# Shott

Shott is an iPhone app that beautifies and redacts screenshots. It uses Swift 6, iOS 26, SwiftUI, and Apple frameworks only. Bundle ID: `oneni.shott.app`.

## Build and ship

- The dev machine has no Mac. GitHub Actions is the compiler. Run CI on a branch with `gh workflow run ci.yml --ref <branch>` and read the run. Failed assertions print in the Test failures step (`gh run view <id> --log`). CI also runs `swift-format` (`.swift-format`) and `actionlint`. Fix style with `scripts/swift-format.sh fix` (needs Docker), or apply `swift-format.patch` from the failed run's artifact.
- `project.yml` generates the Xcode project (`xcodegen generate`). Never commit `*.xcodeproj`.
- Ship directly to `main`. Do not open PRs. Run CI on your branch (`gh workflow run ci.yml --ref <branch>`), rebase on `origin/main`, then push with `git push origin HEAD:main`. Never force-push `main`.
- To ship a build, merge the open `chore(main): release 0.1.x` PR. That PR is the only one release-please opens. Merging it tags `v0.1.x` and uploads the build to TestFlight.
- Use semantic commits (`feat(scope):`, `fix(scope):`, `ci:`, `docs:`). release-please builds `CHANGELOG.md` from `feat` and `fix`.
- The operator allows agents to merge any PR, including `chore(main): release 0.1.x`. Merging the release PR creates the tag and uploads the build to TestFlight. A `vX.Y.Z` tag pushed by hand uploads too. Every upload result is commented on the pinned "TestFlight builds" issue, mentioning the owner. See `docs/testflight.md`.
- The repo is public. Never commit secrets, signing files, or `.env` files.
- The website (`site/`, https://shott.duyet.net) always matches the app. The captures follow the app on their own: after CI passes on main, `screens.yml` runs `scripts/appstore_screens.py` on that run's `ui-screenshots`, commits the store screenshots, README captures and `site/public/screens` when they changed, and redeploys the site. A new screen needs a UI test capture and a pattern in that script. Update the site's copy to match, then deploy (`site.yml` on push to main, or `npx wrangler deploy` from `site/` while the `CLOUDFLARE_API_TOKEN` secret is missing).

## Architecture rules

- `ShottKit/Document/Models.swift` is the single source of the data shape. Change it first, then its callers.
- `ShotDocument` is a value. Undo is a stack of snapshots that share one `SourceImage`. Never copy pixels per snapshot.
- `Renderer.render(_:maxPixel:)` is the only pipeline. Preview and export both call it, so they cannot drift.
- A photo backdrop is `Fill.photo(photoID:blur:)`: the document holds an id, never pixels, so undo snapshots stay cheap. `ShottKit/Presets/PhotoBackdropStore.swift` saves a picked photo once (long side at most 2048 px, plus a 160 px tile copy) in the shared App Group folder, keeps the last 6 (the default backdrop's photo is never evicted) and caches at most 2 decoded images. A Recent keeps its own `backdrop-<id>.jpg` and restores it on open. A missing photo renders the first gradient, like a missing wallpaper, and never throws. The share extension uses the same store. Every feature is in the paid download; there is no in-app purchase.
- Redactions burn in only at render time. A text-hide redaction stores its OCR word boxes, so rendering never runs Vision.
- `ShottKit/` holds pure engine code with no SwiftUI state. `App/` holds the UI.
- Zero third-party dependencies. Scripts in `scripts/` generate the wallpapers and the icon. Ship no third-party or Shottr assets.

## UI rules

- One look: pastel cards on a warm page, near-black ink and one coral accent (`AccentColor`, #FF6B4A). Take every color, radius and title font from `App/Design/Theme.swift`. Do not add themes or a second accent.
- Every screen, the editor included, follows the system appearance. Headings mix a light weight with one bold phrase (`Theme.headline`), panel titles too. Use few, large cards.
- Floating controls are solid cards (`floatingCard` in `Theme.swift`: `Theme.surface` with a soft shadow) or ink capsules, never Liquid Glass (no `.glassEffect`, `.buttonStyle(.glass)`, `.bordered` or system toolbar buttons, and every sheet sets `presentationBackground(Theme.page)`), so every control shares the pastel look. Use SF Symbols and Dynamic Type.
- The editor sits on the warm page like Home: a back chevron on the left (one tap goes back to Home and keeps edits in Recent), a stack button beside it that appears when other Recent edits exist and swaps the editor to one in place (the current edit is kept first), export on the right, and one compact card bar (about 56 points) with the four tools and auto-hide as plain ink symbols and an ink Copy capsule. Panels are single-detent sheets on `Theme.page` with ink Done buttons and `PastelSegmented` instead of system segmented pickers. The canvas shrinks above them so the image stays whole. Space rows by 8 points.
- A redaction has a style (`RedactStyle`: blur, pixelate, solid, erase), a tint, a strength (blur spread, pixelate block size; 1 is the original look) and a target (`RedactTarget`: the whole area, or only the OCR word boxes in it). New boxes blur text by default, a text box's outline fits the words it found (`Redactor.outline`), and a text box with no words covers its whole area. With no panel open, a drag on the image draws a box (mapped through `Layout`, so it works over a backdrop). The picked box shows `RedactionBar` right next to it (above, or below when there is no room) to switch Text or Area and the style, with a color dot that opens the colors and strength in place. It moves with a drag and resizes from its corners. The last choices are remembered.
- A new screenshot (never a reopened Recent) has its private details hidden on open: one full-image Vision pass (`TextFinder.sensitiveBoxes`, language correction off) and `SensitiveText` patterns (email, phone, Luhn card, IBAN, IP, named codes, API keys). It adds text boxes as one undo step and nothing when none is found. Settings turns it off (`EditorModel.autoHideKey` in `SharedContainer.defaults`); the wand in the bar runs it again.
- The Backdrop panel's Image tab starts with "Your photo" (`PhotosPicker`, which needs no Photos permission), then the remembered photos, then the bundled wallpapers. All of them share the Image Blur slider.
- Home is quickest first: a wide Paste tile (only while an image is on the clipboard), then Photos and Files side by side, then a grid of Recent thumbnails, and one floating ink "Edit latest" action that shows the newest screenshot's preview when Photos access is already granted. Each tile carries one line drawing. `design/doodles/doodles.py` draws the line art into `Assets.xcassets/Doodles`, and `design/mockups/build.py` regenerates the target screens. The app icon and the `Mark` image belong to the icon lane (`design/icon`, `scripts/icon.py`). The owner chose the flat corner icon; never change the icon, `Mark`, `ActionIcon` or the site favicons unless the owner asks in so many words, and never inside another change.
- The core loop is open, beautify or redact, then Copy, in 5 taps or fewer. Every new control must serve that loop. Advanced options wait behind a More control.
- Ask for Photos read access only when the user taps the latest-screenshot button. Saving uses add-only access.
- The editor is an overlay inside Home, not a modal cover. A cover presented while a picker closed came up with no safe area.
- A redaction that cannot be burned in makes `Renderer.render` throw. Never export when it throws.
- The action extension ("Edit in Shott" in the share sheet) runs the same `EditorView` as the app, with `App/Editor`, `App/Store`, `App/Design` and the asset catalog. It shares the App Group `group.oneni.shott.app` with the app (entitlements in `project.yml`). `ShottKit/Shared/SharedContainer.swift` is the one place for the group's `UserDefaults` and folder, and falls back to `.standard` and Application Support when the group is unavailable (unit tests, unsigned builds). Settings (default backdrop, redact style and scope, analytics opt-out and id, hints), `RecentStore.shared` and `PhotoBackdropStore.shared` all live there, so Copy and Done in the extension keep the edit in Recent and the app's Home lists it when it returns to the foreground. Analytics runs in the extension too and flushes when it closes. Read every new setting from `SharedContainer.defaults`, never `.standard`.

## Tests

- Unit tests use Swift Testing in `Tests/ShottKitTests/`. Build fixtures in code.
- UI tests launch with `-uitest` (animations off, defaults reset) and `-fixture`, force an appearance with `-appearance dark`, and attach screenshots, so a reviewer can check the UI from the `TestResults` and `ui-screenshots` CI artifacts (7 days). CI retries a failed UI test once.
