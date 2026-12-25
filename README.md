<p align="center">
  <img src="docs/launch/appstore/header-3840x1646.png" alt="Shott. Screenshots that keep secrets." width="100%">
</p>

# Shott

[![CI](https://github.com/duyet/shott/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/duyet/shott/actions/workflows/ci.yml)
[![TestFlight](https://github.com/duyet/shott/actions/workflows/testflight.yml/badge.svg)](https://github.com/duyet/shott/actions/workflows/testflight.yml)

Shott is an iPhone and iPad app that makes a raw screenshot ready to share. Pick a screenshot, add a backdrop, hide what is private, and copy the result.

- [Download Shott on the App Store](https://apps.apple.com/app/id6841496062)
- [Visit the website](https://shott.duyet.net)

<p align="center">
  <img src="docs/launch/readme/home.png" width="24%" alt="Home, with the Paste, Photos and Files tiles that open an image">
  <img src="docs/launch/readme/editor.png" width="24%" alt="The editor, with a screenshot on a gradient backdrop">
  <img src="docs/launch/readme/backdrop.png" width="24%" alt="Backdrop, with gradient swatches under the picture">
  <img src="docs/launch/readme/redact.png" width="24%" alt="A redaction box on a screenshot, with Text and Area, the style and color controls, and delete">
</p>

The four images are captures from the UI tests in CI. `scripts/appstore_screens.py` resizes them.

## Why I built it

I wanted a quick, private screenshot editor on my iPhone, so I built one. Shott is my own project. It ships no third-party assets, and its only third-party code is two analytics SDKs that start only if you say yes.

## What it does

- **Open.** Pick a photo, open a file, or paste an image. **Paste** sits under Photos and Files, only while the clipboard has an image Shott did not just copy.
- **Backdrop.** Put the screenshot on a solid color or a gradient. Sliders set the size outside, the inset inside, the shadow, and the corners. More options set the outer corners and the aspect: auto, square, 4:5, 9:16, or 16:9.
- **Crop.** Drag the crop frame, or lock an aspect. Undo and redo work on every change.
- **Redact.** New screenshots open with emails, phone and card numbers, codes and keys already blurred; **Find private** in Hide looks again. Drag over anything else to blur, pixelate, black out or erase it, or hide only the text, with a color and strength you pick. Shott applies a redaction when it exports, so the hidden pixels are not in the file.
- **Draw and Arrow.** Draw with a pen or a see-through marker, or point with an arrow. Lines, arrows and notes can go on the backdrop around the screenshot too.
- **Text.** Tap Text to add a note and start typing. Hold a word, then tap Copy words, to copy the words around it. A QR code is read only when the hold is on words next to it, or before the screenshot's words have been read. Recognition runs on the iPhone.
- **Export.** Copy a full-resolution PNG, save it to Photos, or share it.
- **Recent.** A copied edit stays on Home and reopens with its backdrop.
- **Share sheet and Shortcuts.** Choose **Edit in Shott** in the share sheet, or add the **Edit in Shott** action to a shortcut.

Every feature is open to everyone. There is no in-app purchase, no subscription and no watermark.

## Build from source

You need a Mac with Xcode and the iOS 26 SDK. The Xcode project is not in the repository. XcodeGen makes it from `project.yml`.

```bash
brew install xcodegen
xcodegen generate
open Shott.xcodeproj
```

Run the **Shott** scheme on an iOS 26 simulator. The app uses Swift 6, Apple frameworks and two analytics packages (Firebase Analytics and PostHog), which Swift Package Manager resolves on the first build.

CI builds and tests a push to `main`. A push which only touches the ignored paths (`**/*.md`, `docs/**`, `site/**`,
`design/**`, `.claude/**`, `.herdr-desk.json`, and `LICENSE`) does not start CI. A branch run is
`gh workflow run ci.yml --ref <branch>`. The UI tests attach their captures to the run as the `ui-screenshots` artifact.

Before pushing, run the checks CI runs: `scripts/check-rules.sh` for the code rules in `AGENTS.md`,
`scripts/swift-format.sh lint` for style (Docker; `fix` rewrites in place), and actionlint for the workflows
(`docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color`).
`scripts/ci-watch.sh <run-id>` waits on a run and reruns jobs cancelled for lack of a runner.

## Release flow

1. Commits on `main` use semantic prefixes, such as `feat(ui):` and `fix(kit):`.
2. release-please reads those commits and opens one pull request, `chore(main): release 0.1.x`.
3. The owner, or an agent the owner asks, merges that pull request. The merge creates the tag `v0.1.x`.
4. The TestFlight workflow archives the tagged commit, uploads the build, and adds it to the internal test group.

[docs/testflight.md](docs/testflight.md) has the one-time setup and the retry command. [docs/launch](docs/launch/README.md) has the App Store copy, the store art, and the scripts that render and upload them.

## Privacy

Everything happens on your iPhone. Shott has no account, no ads, and no tracking across apps. It sends anonymous usage counts and crash reports to Google Analytics and PostHog, never your images, and Settings turns that off.

Shott never asks to read your photos. Saving uses add-only access. The full policy is at [shott.duyet.net/privacy](https://shott.duyet.net/privacy).

## Credits

Shott ships no third-party assets. Its only third-party code is two analytics SDKs, in the app and not the share extension. Scripts in this repository generate the wallpapers, the icon, and the line art. [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) has the details.
