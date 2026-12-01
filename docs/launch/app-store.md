# App Store listing for Shott

Paste each block into App Store Connect. Every field shows its limit and its count. Run `python3 scripts/launch_copy_check.py` after you edit a block. It checks the counts, the banned words, the dashes, and competitor names.

The copy matches `main` at `4b60201` (release 0.1.3). A feature that is not on `main` is marked "coming soon" in the copy and in the ledger below.

## Claim ledger

Every sentence in the listing traces to a row here.

| Claim | Status on main | Evidence |
| --- | --- | --- |
| Backdrop: 8 solid colors, 18 gradients with Linear or Mesh, 8 bundled wallpapers with blur | Live | `ShottKit/Presets/BackdropPresets.swift`, `App/Editor/Panels/BackdropPanel.swift` |
| Sliders for backdrop, shadow, inset, outer radius, inner radius | Live | `BackdropPanel.swift` |
| Aspect: auto, 1:1, 4:5, 9:16, 16:9 | Live | `Aspect` in `Models.swift` |
| Crop, zoom 1x to 16x, undo and redo, size label | Live | `CropPanel.swift`, `Canvas.swift`, `EditorView.swift` |
| Copy full-resolution PNG, Save to Photos, Share | Live | `ExportBar.swift` |
| Open latest screenshot, Paste, Photos picker | Live | `HomeView.swift`, `LatestScreenshot.swift` |
| Photos read access asked only on tap, saving is add-only | Live | `AGENTS.md`, `ExportBar.swift` |
| Shortcuts action "Edit in Shott" with an image input | Live | `EditInShottIntent.swift` |
| Share sheet action "Edit in Shott" (preview and Copy) | Live, copy only | `ShottAction/ActionRootView.swift` |
| Editing inside the share sheet | Coming soon | The action does not host the editor yet |
| Redact: pixelate, erase, hide text | Coming soon | Toolbar shows SOON, `Redactor.apply` returns the image unchanged. Engine is on `feat/kit-redact` |
| Text and QR: copy text, open QR links | Coming soon | Toolbar shows SOON. Engine is on `feat/kit-redact` |
| Shott Pro one-time purchase | Coming soon | Only on `feat/pro`. Today every feature is free |
| No account, no tracking, no analytics, no network calls of its own | Live | No `URLSession`, analytics, or SDK in `App/`, `ShottKit/`, `ShottAction/`. iOS may download an iCloud photo for Shott, but Shott sends nothing |
| "Three taps" | False on main | Open latest, Backdrop, Done, Copy is four taps. Two taps with a saved default backdrop. The copy says "a few taps" |

## Before you submit

1. Review rejects listings that promise features the binary lacks (Guideline 2.3). If Redact, Text and QR, or Pro have not landed in the build you submit, delete the sections and sentences listed in "Trim list" below.
2. Do not name any other app anywhere in the listing (Guideline 2.3.7). The copy here names none, and the checker fails if one slips in.
3. Publish the privacy page, or change `AppLinks.privacy` on `feat/pro`, before you set the privacy URL.
4. Create the `oneni.shott.app.pro` in-app purchase first if you ship Pro. See the operator checklist in `docs/app-store.md` on `feat/pro`.

## Name

### Name (limit 30)

```text
Shott – Screenshot Editor
```

Count: 25/30

## Subtitle

### Subtitle (limit 30)

```text
Beautify, redact, copy text
```

Count: 27/30

Fallback if Redact and Text and QR are not in the build:

### Subtitle fallback (limit 30)

```text
Backdrops for your screenshots
```

Count: 30/30

## Promotional text

You can change this at any time without a new build.

### Promotional text (limit 170)

```text
Open your latest screenshot, add a backdrop, and copy it. A few taps, all on your iPhone. Free to use, no account, no tracking.
```

Count: 127/170

## Description

### Description (limit 4000)

```text
Shott makes a raw screenshot look finished. Open your latest screenshot, add a backdrop, and copy it. That is the whole loop.

I built Shott for myself, because I wanted a fast, private screenshot editor on my iPhone. Now it is yours too.

BEAUTIFY
• Put your screenshot on a backdrop. Pick a solid color, a gradient, a mesh gradient, or one of 8 bundled wallpapers.
• Set padding, shadow, inset, and the outer and inner corner radius with sliders.
• Choose the shape of the result: auto, square, 4:5, 9:16, or 16:9.
• Crop freely or lock an aspect. Pinch to zoom up to 16x and check every pixel.
• Undo and redo every change.
• Copy a full-resolution PNG, save it to Photos, or share it.

REDACT (coming soon)
• Drag over a name, a number, or a token to hide it.
• Pixelate the area, erase it, or hide only the text inside it.
• Redactions are applied when you export, so the hidden pixels are not in the file you share.

TEXT & QR (coming soon)
• Drag over any area to read the text in it and copy it.
• QR codes in a screenshot show their link before you open it.
• Recognition runs on your iPhone.

SHARE SHEET & SHORTCUTS
• Choose Edit in Shott in the share sheet to preview an image and copy it. Editing inside the share sheet is coming soon.
• The Edit in Shott action for Shortcuts opens any image in the editor. Add it to a shortcut and run it from Back Tap or the Action Button.
• Paste an image, pick one from Photos, or open your latest screenshot from the home screen.

PRIVACY
• Everything happens on your iPhone.
• No account. No ads. No tracking. No analytics.
• Shott asks for access to your photos only when you tap Edit latest screenshot. Saving uses add-only access.

SHOTT PRO (coming soon)
Shott is free to download, with no watermark. Shott Pro is a single purchase, with no subscription. It unlocks mesh gradients, image backdrops, a default backdrop for every new screenshot, and the tools I add next. Solid colors, linear gradients, every slider, crop, redaction, text and QR, copy, save, and share stay free.

Shott is an early release, and I read every piece of feedback. Tell me what is missing from the support link below.
```

Count: 2152/4000

## Keywords

Words already in the name or subtitle are left out, because Apple indexes them anyway.

### Keywords (limit 100)

```text
backdrop,gradient,background,wallpaper,crop,blur,pixelate,censor,hide,ocr,qr,capture,privacy,clean
```

Count: 98/100

## What's New in 0.1

### What's New (limit 4000)

```text
First release.

• Open your latest screenshot, paste an image, or pick one from Photos.
• Add a backdrop: solid colors, gradients, mesh gradients, and 8 wallpapers.
• Adjust padding, shadow, inset, and corner radius. Choose an aspect.
• Crop, zoom to 16x, undo, and redo.
• Copy a full-resolution PNG, save to Photos, or share.
• Edit in Shott works from the share sheet and from Shortcuts.

Coming soon: redaction, text and QR recognition, and Shott Pro.
```

Count: 455/4000

## Trim list

If the build lacks a feature, remove its lines and use the fallback subtitle.

| Missing from the build | Remove from the description | Also change |
| --- | --- | --- |
| Redact | The REDACT section | Subtitle fallback, and the keywords `pixelate,censor,hide` |
| Text and QR | The TEXT & QR section | The keywords `ocr,qr` |
| Shott Pro | The SHOTT PRO section and the last line of What's New | Nothing else. Every feature is free in that build |
| Share sheet editing is still copy only | Nothing | Keep the sentence as written |

## URLs and contact

| Field | Value |
| --- | --- |
| Support URL | `https://github.com/duyet/shott/issues` |
| Marketing URL | `https://shott.oneni.vn` (placeholder, publish it or leave the field empty) |
| Privacy Policy URL | `https://shott.oneni.vn/privacy` (placeholder, same one the app links to on `feat/pro`) |
| Copyright | `2026 <your name>` (fill in before you submit) |

## App Privacy

Answer: **Data Not Collected**.

Why this is true on `main`. The app has no accounts, no analytics, no ad SDK, no crash reporter, and no third-party code. It makes no network request of its own. Photos stay on the device, and recognition uses Apple's on-device Vision framework. An in-app purchase goes through Apple and gives the developer no personal data.

## Other fields

| Field | Value |
| --- | --- |
| Primary category | Photo & Video |
| Secondary category | Productivity |
| Age rating | 4+ (no objectionable content) |
| Price | Free, with one in-app purchase when Pro ships |
| Export compliance | No encryption beyond Apple's (`ITSAppUsesNonExemptEncryption` is NO in the build) |

## App Review notes

```text
No account or sign-in is needed. Open the app, tap Edit latest screenshot, and allow Photos access. Tap Backdrop, then Done, then Copy. Photos access is requested only at that tap, and saving uses add-only access. If you have no screenshot, tap Photos or Paste instead.
```
