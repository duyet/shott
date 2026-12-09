# App Store listing for Shott

`scripts/asc_metadata.json` is the source of truth: the **App Store metadata** workflow (`.github/workflows/appstore.yml`) pushes it to App Store Connect with `scripts/asc_metadata.py` and uploads the art with `scripts/asc_assets.py`. This page mirrors it for reading. Run `python3 scripts/launch_copy_check.py --fix` after you edit a block here.

The copy describes only what the build does. Submit a build that has auto-hide and the Redact style (release 0.1.12 or later).

## Claim ledger

Every sentence in the listing traces to a row here.

| Claim | Evidence |
| --- | --- |
| Auto-hide on open: emails, phone and card numbers, IBANs, IP addresses, codes, keys; Find private in Hide runs it again; Settings turns it off | `ShottKit/Recognize/SensitiveText.swift`, `TextFinder.sensitiveBoxes`, `EditorModel.hidePrivateDetails`, `SettingsView.swift` |
| Blur, Pixelate, Redact, Erase; text or area; color and strength | `RedactStyle` in `Models.swift`, `Redactor.swift`, `RedactControls.swift` |
| Backdrop: solid colors, 18 gradients with Linear or Mesh, 12 wallpapers, your own photo, blur | `BackdropPresets.swift`, `BackdropPanel.swift`, `PhotoBackdropStore.swift` |
| Padding, shadow, inset, corner radius; aspect auto, 1:1, 4:5, 9:16, 16:9 | `Backdrop`, `Aspect` in `Models.swift` |
| Crop, rotate, zoom to 16x, undo and redo | `CropPanel.swift`, `Canvas.swift`, `History.swift` |
| Copy text, read QR codes; Join lines and Open link | `TextFinder.recognize`, `RecognizedCopy`, a hold in `SelectionOverlay.swift`, `EditorView.textResultBar` |
| Arrow tool: four styles, color, width, bend | `ArrowStyle` in `Models.swift`, `ArrowBar`, `ArrowOverlay` |
| Draw: pen, see-through marker, eraser, color and width, tap a line to move or delete it | `Stroke`, `StrokeKind` in `Models.swift`, `StrokeRenderer`, `DrawPanel`, `StrokeOverlay`, `StrokeBar`, `docs/design/draw.md` |
| Text notes: a placeholder note to edit later, four looks, five fonts, left, center or right, five colors, a size as big as the picture, drag to move, a corner to size and turn freely | `TextNote`, `TextStyle`, `TextFont`, `TextAlign` in `Models.swift`, `TextPanel`, `NoteControls`, `NoteOverlay`, `docs/design/text.md` |
| Several screenshots: up to six from + in the editor (Home's Photos opens one), row, column, grid or cascade, gap, align, same size, one backdrop, one copied picture, strip with replace, duplicate, delete and reorder | `ShotImage`, `ShotDocument.maxImages`, `Arrangement` in `Models.swift`, `ImageStrip.swift`, `LayoutControls.swift`, `docs/design/multi-image.md` |
| iPhone upright and on its side, iPad in every orientation and window size | `TARGETED_DEVICE_FAMILY` and the orientation keys in `project.yml`, `LayoutStyle.swift` |
| Paste, Photos, Files; Recent | `HomeView.swift`, `RecentStore.swift` |
| Share sheet and Shortcuts "Edit in Shott" with the full editor | `ShottAction/`, `EditInShottIntent.swift` |
| Paid download, no in-app purchase | No StoreKit code |
| Anonymous usage and crash reports only after consent | `App/Analytics`, `CrashReporter.swift`, `UsageConsentCard` |

## Before you submit

1. The App Store version follows the build: `versionString` is `auto`, so the script uses `MARKETING_VERSION` from `Config/Base.xcconfig` and renames an editable version to match.
2. Do not name any other app in the listing (Guideline 2.3.7). Keep "free" out of the name, subtitle, keywords and screenshots.
3. Confirm the Paid Apps Agreement, banking and tax are Active and the price is set (`docs/app-store.md`).
4. In PostHog project settings, turn on "Discard client IP data" so the privacy answers below stay true.

## Name

### Name (limit 30)

```text
Shott – Screenshot Editor
```

Count: 25/30

## Subtitle

### Subtitle (limit 30)

```text
Blur, Redact, Beautify
```

Count: 22/30

## Promotional text

You can change this at any time without a new build.

### Promotional text (limit 170)

```text
Open a screenshot and Shott hides emails, phone and card numbers, codes and keys for you. Blur or redact the rest, add a backdrop, then copy. Images stay on your device.
```

Count: 169/170

## Description

### Description (limit 4000)

```text
Shott is a screenshot editor for iPhone and iPad that hides what is private and makes the rest look good. Open a screenshot, check what Shott hid, blur or redact anything else, add a backdrop, and copy. Put up to six screenshots in one edit if you want them side by side. Everything happens on your device.

HIDE WHAT IS PRIVATE
• When a screenshot opens, Shott looks for common private details, such as email addresses, phone and card numbers, IBANs, IP addresses, one-time codes and API keys, and hides them for you. Check the result before you share, tap Find private in Hide to look again, or turn it off in Settings.
• Drag over anything to hide it. Hide only the words in the box, or the whole area.
• Four styles: Blur, Pixelate, Redact (a solid bar) and Erase (fills from the edges, so nothing of the original is left).
• Pick the color and set how strong the blur or how coarse the blocks are.
• Move a box by dragging it, and resize it from its corners.

DRAW AND POINT
• Tap Draw to draw with a pen, or mark words with a see-through marker that leaves them readable. The eraser takes a line away.
• Tap Arrow and drag on the image to point at something, in four styles: bold, outline, line or double.
• Pick its color and width, and drag its middle to bend it.
• Lines, arrows and notes can sit on the backdrop around the screenshot too, and they move with it.

ADD TEXT
• Tap Text and a note appears on the picture. Tap it to edit the words, or tap the image for another. What you see is what you copy.
• Four looks: a label on a pill, plain words, an outline or a highlight. Pick one of five fonts, left, center or right, a color and a size.
• Drag a note to move it, and drag its corner to size and turn it, as big as the picture.

SEVERAL SCREENSHOTS
• Tap + in the editor to add more screenshots to the edit, up to six. They sit together on one backdrop and copy as one picture.
• Lay them out in a row, a column, a grid or a cascade. Set the gap, how they line up, and whether they share one size.
• Tap a screenshot to work on it: its own crop, hidden details, arrows, drawing and text. Hold one in the strip to replace, duplicate or delete it, or drag it to change the order.

BEAUTIFY
• Put your screenshot on a backdrop: solid colors, 18 gradients in linear or mesh style, 12 wallpapers, or your own photo, with blur.
• Set padding, shadow, inset and corner radius. Drag the screenshot to place it.
• Choose the shape: auto, square, 4:5, 9:16 or 16:9.
• Crop freely or lock an aspect, and rotate.
• Pinch to zoom up to 16x. Undo and redo every change.
• New screenshots open with the last backdrop you picked.

COPY TEXT
• Hold a finger on a word in the image to copy the text around it. Tap Join lines to turn wrapped lines into one.
• Hold on a QR code to read it. Tap Open link when what you copied holds a web address.

OPEN AND SHARE FROM ANYWHERE
• Paste an image, or pick one from Photos or Files.
• Use Shott upright or on its side on iPhone, and in every orientation and window size on iPad.
• Take a screenshot, tap Share, then Edit in Shott: the full editor opens right in the share sheet.
• Use the Edit in Shott action in Shortcuts, and run it from Back Tap or the Action button.
• Copy a full-resolution PNG, save it to Photos, or share it.
• Every copied edit stays in Recent on Home, ready to reopen.

PRIVATE BY DESIGN
• Your images and the text in them never leave your device.
• No account. No ads. No tracking across apps.
• Shott asks before it shares anonymous usage counts and crash reports, and a switch in Settings changes your answer.
• Shott never asks to read your photos. Saving uses add-only access.

EVERYTHING INCLUDED
• Every tool and backdrop is in the app. No subscription and no in-app purchase.

Shott is a small, focused app, and I read every piece of feedback. Tell me what is missing through the support link below.
```

Count: 3724/4000

## Keywords

No word from the name, the subtitle or the category (Graphics & Design, Photo & Video), no plural of one, and no word of two letters or fewer. Commas, no spaces. `scripts/launch_copy_check.py` enforces this. The reasons are in [`aso-2026-12.md`](aso-2026-12.md).

### Keywords (limit 100)

```text
pixelate,censor,hide,private,sensitive,image,text,copy,ocr,backdrop,background,wallpaper,gradient
```

Count: 97/100

## What's New

Not shown for a first version. `scripts/asc_metadata.json` (`version.localization.whatsNew`) holds the text for the next update, and `appstore.yml` pushes it.

### What's New (limit 4000)

```text
• New bar: six named tools, Backdrop, Draw, Arrow, Text, Hide and Crop, with a dot under each one the edit uses. Draw is for the pen, the marker and the eraser, and Arrow has its own tool.
• Lines, arrows and notes can go on the backdrop around the screenshot, not only on it, and they move with their screenshot.
• The wand is gone from the bar. Shott still hides private details when a screenshot opens; tap Find private in Hide to look again.
• Dark mode is a warm cocoa.
• Put up to six screenshots in one edit: tap + in the editor to add more, and lay them out on one backdrop in a row, column, grid or cascade. Copy them as one picture.
• Text: a note now appears on the picture for you to edit later, and you can drag its corner to any size, as big as the picture.
```

Count: 409/4000

## URLs and contact

| Field | Value |
| --- | --- |
| Support URL | `https://shott.duyet.net/support/` |
| Marketing URL | `https://shott.duyet.net/` |
| Privacy Policy URL | `https://shott.duyet.net/privacy/` |
| Contact email | `me@duyet.net` |
| Copyright | `2026 Duyet Le` |

## App Privacy

Answer: **Data Collected**, not linked to you, not used for tracking. Tracking: No.

| Type | Purpose | Linked | Tracking |
| --- | --- | --- | --- |
| Usage Data, Product Interaction | Analytics | No | No |
| Diagnostics, Crash Data | App Functionality, Analytics | No | No |
| Diagnostics, Performance Data (a time band for the look for private details) | Analytics | No | No |
| Identifiers, Device ID (Firebase's app instance id and PostHog's random id, each reset on opt-out) | Analytics | No | No |
| Usage Data, Other Usage Data (Firebase and PostHog SDK usage records) | Analytics | No | No |
| Location, Coarse Location (GA4 derives it from the IP address) | Analytics | No | No |
| Diagnostics, Other Diagnostic Data (Firebase Installations and the crash library inside posthog-ios declare it in their own SDK manifests, so the answer matches them) | Analytics | No | No |

These match both `PrivacyInfo.xcprivacy` manifests (product interaction, device ID, crash data, performance data). The app's manifest adds other usage data, other diagnostic data and coarse location for the Firebase and PostHog SDKs, which only the app links. `docs/analytics.md` lists every event. Images, recognized text and file names are never sent. Nothing is sent until the user agrees on first launch, and the share extension follows the same answer.

## Other fields

| Field | Value |
| --- | --- |
| Primary category | Graphics & Design |
| Secondary category | Photo & Video |
| Age rating | 4+ (every question No or None; `asc_metadata.py agerating`) |
| Price | Paid, one-time, no in-app purchase |
| Devices | iPhone and iPad (`TARGETED_DEVICE_FAMILY: "1,2"`); iPad needs a 13-inch screenshot set, see `docs/app-store.md` step 7 |
| Export compliance | `ITSAppUsesNonExemptEncryption` is NO |

## App Review notes

### App Review notes (limit 4000)

```text
No account or sign-in is needed. Every feature is included in the paid download; there is no in-app purchase.

1. Launch Shott. The first launch shows a card asking to share anonymous usage counts and crash reports. Tap Share or No thanks; nothing is sent before an answer.
2. On Home, tap Photos to pick a screenshot, or Files to open one. Neither needs a permission prompt. While an image is on the clipboard, a wide Paste card shows above them.
3. When a screenshot opens, Shott automatically blurs common private details it finds (emails, phone and card numbers, codes, keys). This is intended. Use any screenshot that shows an email address or a phone number to see it. Turn it off in Settings (gear on Home), "Hide private details", or tap Find private in the Hide panel to look again.
4. Bottom bar, left to right, each with its name under it: Backdrop, Draw, Arrow, Text, Hide, Crop, then Copy. A small dot under a name means the edit uses that tool. On a narrow phone Copy shows as a round button with no word.
- Backdrop: pick a gradient or tap Image, Your photo; tap Done.
- Hide: drag over text on the image. The bar next to the box has a Text or Area switch (tap to flip), then Blur, Pixelate, Redact and Erase as one row of buttons, then the colors and the strength slider where the style has them.
- Draw: pick the Pen or the Marker and draw with one finger; two fingers move the picture. The Eraser removes a line it crosses. With no tool open, tap a line to move it, recolor it or delete it.
- Arrow: drag on the image to draw an arrow, then pick a style, a color and a width. Drag its middle to bend it.
- Text: opening it puts a note that says Text on the picture, and a tap on the image adds another. Tap a note to edit its words in the field above the keyboard, then tap the check mark. The note keeps a bar next to it with four looks, five fonts, left, center or right, colors and a size slider. Drag the note to move it, and drag its corner to size and turn it, as big as the picture.
- Copy text (not the Text tool): with no tool open, hold a finger on a word in the image. The words around it are copied, a bar offers Join lines and Open link, and QR codes are read too.
- Copy puts a full-resolution PNG on the pasteboard. The export button at top right saves (add-only Photos access) or shares.
5. iPad: Shott runs on iPad in every orientation and window size. On an iPad in a wide window, and on an iPhone on its side, the controls sit beside the image and a tool's panel opens in a column next to it instead of a sheet.
6. Share extension: take a screenshot, tap Share, then Edit in Shott (if missing, tap Edit Actions and enable it). The same editor opens in the sheet.
7. Shortcuts: add the "Edit in Shott" action with an image input and run it.

Data: images, recognized text and anything you type never leave the device. Optional anonymous usage counts and MetricKit crash summaries go to PostHog and Google Analytics over HTTPS, only after the first-launch answer; Settings, "Share anonymous usage" turns them off. Shott does not read the advertising identifier, shows no tracking prompt and has no ads; Google Analytics ad storage and personalization are off.
```

Count: 3163/4000
