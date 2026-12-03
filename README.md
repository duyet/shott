<p align="center">
  <img src="docs/launch/appstore/header-3840x1646.png" alt="Shott. Make your screenshot beautiful." width="100%">
</p>

# Shott

[![CI](https://github.com/duyet/shott/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/duyet/shott/actions/workflows/ci.yml)
[![TestFlight](https://github.com/duyet/shott/actions/workflows/testflight.yml/badge.svg)](https://github.com/duyet/shott/actions/workflows/testflight.yml)

Shott is an iPhone app that makes a raw screenshot ready to share. Open your latest screenshot, add a backdrop, hide what is private, and copy the result.

- [Join the beta on TestFlight](https://testflight.apple.com/join/6Abrt6K6)
- [Visit the website](https://shott.duyet.net)

<p align="center">
  <img src="docs/launch/readme/home.png" width="24%" alt="Home, with the Paste, Photos and Files tiles that open an image">
  <img src="docs/launch/readme/editor.png" width="24%" alt="The editor, with a screenshot on a gradient backdrop">
  <img src="docs/launch/readme/backdrop.png" width="24%" alt="The Backdrop panel, with gradient swatches and sliders">
  <img src="docs/launch/readme/redact.png" width="24%" alt="A redaction box on a screenshot, with Text and Area, the style and color controls, and delete">
</p>

The four images are captures from the UI tests in CI. `scripts/appstore_screens.py` resizes them.

## Why I built it

I wanted a quick, private screenshot editor on my iPhone, so I built one. Shott is my own project. It ships no third-party code and no third-party assets.

## What it does

- **Open.** Tap **Edit latest**, the wide card at the top of Home (it shows **Paste** instead while an image is on the clipboard). You can also pick a photo, open a file, or paste an image.
- **Backdrop.** Put the screenshot on a solid color or a gradient. Sliders set the size, the shadow, and the corners. More options set the inset and the aspect: auto, square, 4:5, 9:16, or 16:9.
- **Crop.** Drag the crop frame, or lock an aspect. Undo and redo work on every change.
- **Redact.** New screenshots open with emails, phone and card numbers, codes and keys already blurred. Drag over anything else to blur, pixelate, black out or erase it, or hide only the text, with a color and strength you pick. Shott applies a redaction when it exports, so the hidden pixels are not in the file.
- **Text.** Drag over text or a QR code to copy it. Recognition runs on the iPhone.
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

Run the **Shott** scheme on an iOS 26 simulator. The app uses Swift 6 and Apple frameworks only, so there are no packages to resolve.

CI builds and tests every push to `main`. The UI tests attach their captures to the run as the `ui-screenshots` artifact.

## Release flow

1. Commits on `main` use semantic prefixes, such as `feat(ui):` and `fix(kit):`.
2. release-please reads those commits and opens one pull request, `chore(main): release 0.1.x`.
3. The owner, or an agent the owner asks, merges that pull request. The merge creates the tag `v0.1.x`.
4. The TestFlight workflow archives the tagged commit, uploads the build, and adds it to the internal test group.

[docs/testflight.md](docs/testflight.md) has the one-time setup and the retry command. [docs/launch](docs/launch/README.md) has the App Store copy, the store art, and the scripts that render and upload them.

## Privacy

Everything happens on your iPhone. Shott has no account, no ads, and no tracking across apps. It sends anonymous usage counts and crash reports, never your images, and Settings turns that off.

Shott asks for access to your photos only when you tap **Edit latest**. Saving uses add-only access. The full policy is at [shott.duyet.net/privacy](https://shott.duyet.net/privacy).

## Credits

Shott ships no third-party code and no third-party assets. Scripts in this repository generate the wallpapers, the icon, and the line art. [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) has the details.
