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
| Crop, rotate, zoom in to 64 times or one pixel at 40 points, undo and redo | `CropPanel.swift`, `Canvas.swift`, `ZoomRange.swift`, `History.swift` |
| Copy text: a hold on a word, then Copy words, reads the whole lines around it, and a QR code there; Join lines and Open link | `EditorModel.openHoldMenu`, `EditorModel.copyText(atCanvas:)`, `TextFinder.recognize`, `RecognizedCopy` |
| A tap on a word hides it | `EditorModel.tapPicture(at:)`, `tappableWords` |
| New screenshots open with the last backdrop; light and dark follow the system, dark is a warm cocoa | `SettingKey.lastBackdrop`, `Theme.swift` |
| Arrow tool: four styles, color, width, bend | `ArrowStyle` in `Models.swift`, `ArrowBar`, `ArrowOverlay` |
| Draw: pen, see-through marker, eraser, color and width, tap a line to move or delete it | `Stroke`, `StrokeKind` in `Models.swift`, `StrokeRenderer`, `DrawPanel`, `StrokeOverlay`, `StrokeBar`, `docs/design/draw.md` |
| Text notes: a placeholder note to edit later, four looks, five fonts, left, center or right, five colors, a size as big as the picture, drag to move, a corner to size and turn freely | `TextNote`, `TextStyle`, `TextFont`, `TextAlign` in `Models.swift`, `TextPanel`, `NoteControls`, `NoteOverlay`, `docs/design/text.md` |
| Several screenshots: up to six from + in the editor (Home's Photos opens one), row, column, grid or cascade, gap, align, same size, one backdrop, one copied picture, strip with replace, duplicate, delete and reorder | `ShotImage`, `ShotDocument.maxImages`, `Arrangement` in `Models.swift`, `ImageStrip.swift`, `LayoutControls.swift`, `docs/design/multi-image.md` |
| iPhone upright and on its side, iPad in every orientation and window size | `TARGETED_DEVICE_FAMILY` and the orientation keys in `project.yml`, `LayoutStyle.swift` |
| Paste, Photos, Files; Recent | `HomeView.swift`, `RecentStore.swift` |
| Share sheet and Shortcuts "Edit in Shott" with the full editor | `ShottAction/`, `EditInShottIntent.swift` |
| Every tool and backdrop is in the app, nothing to unlock (a paid download with no in-app purchase; the listing itself uses no price words) | No StoreKit code |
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
Blur, redact, beautify. Done.
```

Count: 29/30

## Promotional text

You can change this at any time without a new build.

### Promotional text (limit 170)

```text
About to share a screenshot with your email in it? Shott hides it the moment it opens. Add a backdrop, point an arrow, tap Copy. Your images stay on your device.
```

Count: 161/170

## Description

### Description (limit 4000)

```text
Shott is the screenshot editor that hides your email before you hit send. Open a screenshot on iPhone or iPad and Shott hides the private details it spots. Blur or redact anything else, drop it on a backdrop, tap Copy. Done. Your images never leave your device.

HIDE THE PRIVATE BITS
• Open a screenshot and Shott looks for the usual suspects: email addresses, phone and card numbers, IBANs, IP addresses, one-time codes and API keys. It hides what it finds. Have a look before you share, tap Find private in Hide to look again, or turn it off in Settings.
• Tap a word and it is hidden. Drag a box over anything else.
• Hide only the words in the box, or the whole area.
• Four styles: Blur, Pixelate, Redact (a solid bar) and Erase (fills in from the edges, so nothing of the original is left).
• Pick a color, then set how soft the blur is or how chunky the blocks are.
• Drag a box to move it. Pull a corner to resize it.

MAKE IT PRETTY
• Drop your screenshot on a backdrop: solid colors, 18 gradients in linear or mesh, 12 wallpapers, or a photo of your own, with a blur slider.
• Tune the size, shadow, inset and corners. Drag the screenshot to put it where you want.
• Pick a shape: auto, square, 4:5, 9:16 or 16:9.
• Crop by hand or lock an aspect, and turn it a quarter at a time.
• Shott remembers your last backdrop, so the next screenshot opens already dressed.

POINT, DRAW, TYPE
• Arrow: drag to point at the good part. Four styles (bold, outline, line and double), your pick of color and width, and a middle you can bend.
• Draw: a pen, a see-through marker that leaves the words readable, and an eraser for regrets.
• Text: tap Text and start typing, right on the picture. Four looks (label, plain, outline and highlight), five fonts, and a corner you drag to size and turn it, as big as the picture.
• Arrows, lines and notes can sit on the backdrop around the screenshot too, and they move with it.

SEVERAL SCREENSHOTS, ONE PICTURE
• Add more screenshots from the editor, up to six. They share one backdrop and copy as one picture.
• Lay them out in a row, a column, a grid or a cascade. Set the gap, how they line up, and whether they share one size.
• Tap one to work on it: its own crop, hidden details, arrows, drawing and text. Hold one in the strip to replace, duplicate or delete it, or drag it to reorder.

GRAB THE WORDS
• Hold on a word and tap Copy words to copy the text around it. Join lines turns wrapped lines into one.
• A QR code in that spot is read too, and Open link appears when what you copied has a web address.

IN AND OUT
• Paste an image, or pick one from Photos or Files.
• Take a screenshot, tap Share, then Edit in Shott: the whole editor opens right in the share sheet.
• Add the Edit in Shott action in Shortcuts, and run it from Back Tap or the Action button.
• Copy a full-resolution PNG, save it to Photos, or share it.
• Every edit stays in Recent on Home, ready to pick up again.
• Works upright or sideways on iPhone, and in every orientation and window size on iPad.
• Pinch to zoom in until you can count the pixels. Undo and redo every step.
• Light or dark, it follows your system. Dark is a warm cocoa.

PRIVATE BY DESIGN
• Your images and the words in them never leave your device.
• No account. No ads. No tracking across apps.
• Shott asks before it shares anonymous usage counts and crash reports, and a switch in Settings changes your answer.
• Shott never asks to read your photo library. Saving uses add-only access.

ALL IN
• Every tool and every backdrop is in the app from the first launch. Nothing to unlock.

Shott is a small, focused app, and I read every piece of feedback. Tell me what is missing through the support link below.
```

Count: 3706/4000

## Keywords

No word from the name, the subtitle or the category (Graphics & Design, Photo & Video), no plural of one, and no word of two letters or fewer. Commas, no spaces. `scripts/launch_copy_check.py` enforces this. The reasons are in [`aso-2026-12.md`](aso-2026-12.md).

### Keywords (limit 100)

```text
pixelate,censor,hide,private,image,text,annotate,markup,arrow,highlight,draw,background,copy,collage
```

Count: 100/100

## What's New

`scripts/asc_metadata.json` (`version.localization.whatsNew`) holds the text for the next update, and `appstore.yml` pushes it. Version 0.1.32 changes nothing in the app since 0.1.31, so the text says only that the listing has a new look.

### What's New (limit 4000)

```text
Two or more screenshots? Pick one to resize it from a corner, turn it with the knob or move it with the grip; its marks and hidden areas go with it. Hold a line, arrow or note to bring it to the front or send it to the back, and a tap now picks the one on top. Add sits in the tool row, Backdrop shows pictures before colors, and Copy wears a softer peach.
```

Count: 356/4000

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
- Text: opening it puts a note that says Text on the picture, and a tap on the image adds another. Tap a note to edit its words right on the picture, then tap the check mark. The note keeps a bar next to it with four looks, five fonts, left, center or right, colors and a size slider. Drag the note to move it, and drag its corner to size and turn it, as big as the picture.
- Copy text (not the Text tool): with no tool open, hold a finger on a word in the image. The words around it are copied, a bar offers Join lines and Open link, and QR codes are read too.
- Copy puts a full-resolution PNG on the pasteboard. The export button at top right saves (add-only Photos access) or shares.
5. iPad: Shott runs on iPad in every orientation and window size. On an iPad in a wide window, and on an iPhone on its side, the controls sit beside the image and a tool's panel opens in a column next to it instead of a sheet.
6. Share extension: take a screenshot, tap Share, then Edit in Shott (if missing, tap Edit Actions and enable it). The same editor opens in the sheet.
7. Shortcuts: add the "Edit in Shott" action with an image input and run it.

Data: images, recognized text and anything you type never leave the device. Optional anonymous usage counts and MetricKit crash summaries go to PostHog and Google Analytics over HTTPS, only after the first-launch answer; Settings, "Share anonymous usage" turns them off. Shott does not read the advertising identifier, shows no tracking prompt and has no ads; Google Analytics ad storage and personalization are off.
```

Count: 3183/4000
