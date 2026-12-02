# App Store listing for Shott

Paste each block into App Store Connect. Every field shows its limit and its count. Run `python3 scripts/launch_copy_check.py` after you edit a block. It checks the counts, the banned words, the dashes, and competitor names.

The copy matches the shipped binary (release 0.1.4 and later). It describes only what the build does. Redact, and Text and QR, are not in the listing until those tools ship.

## Claim ledger

Every sentence in the listing traces to a row here.

| Claim | Status on main | Evidence |
| --- | --- | --- |
| Backdrop: 8 solid colors, 18 gradients with Linear or Mesh, 8 bundled wallpapers with blur | Live | `ShottKit/Presets/BackdropPresets.swift`, `App/Editor/Panels/BackdropPanel.swift` |
| Mesh gradients and all 8 wallpapers need Shott Pro | Live | `BackdropPanel.swift` shows `ProBadge` on them |
| Sliders for backdrop, shadow, inset, outer radius, inner radius | Live | `BackdropPanel.swift` |
| Aspect: auto, 1:1, 4:5, 9:16, 16:9 | Live | `Aspect` in `Models.swift` |
| Crop, zoom 1x to 16x, undo and redo, size label | Live | `CropPanel.swift`, `Canvas.swift`, `EditorView.swift` |
| Copy full-resolution PNG, Save to Photos, Share | Live | `ExportBar.swift` |
| Open latest screenshot, Paste, Photos picker, Open File | Live | `HomeView.swift`, `LatestScreenshot.swift` |
| Photos read access asked only on tap, saving is add-only | Live | `AGENTS.md`, `ExportBar.swift` |
| Shortcuts action "Edit in Shott" with an image input | Live | `EditInShottIntent.swift` |
| Share sheet action "Edit in Shott" (preview and Copy) | Live, copy only | `ShottAction/ActionRootView.swift` |
| Shott Pro one-time purchase: mesh gradients, wallpapers, Set as Default | Live | `PaywallView.swift`, `PurchaseStore.swift`, `Config/Shott.storekit` |
| No account, no tracking, anonymous usage stats that Settings turns off | Live | `App/Analytics` posts batched events and MetricKit crash reports to PostHog over `URLSession`, with no SDK. It does nothing in the share extension, UI tests or unit tests. Images, recognized text and file names are never sent. iOS may download an iCloud photo for Shott |
| Redact: pixelate, erase, hide text | Not in the listing | Toolbar shows SOON until the redact lane lands |
| Text and QR: copy text, open QR links | Not in the listing | Toolbar shows SOON until the OCR lane lands |
| Editing inside the share sheet | Not in the listing | The action does not host the editor |

## Before you submit

1. Review rejects listings that promise features the binary lacks (Guideline 2.3). When Redact, or Text and QR, land in the build you submit, add their sections and keywords back (`pixelate,censor,ocr,qr`, check the 100-byte limit) and delete line 3 of the App Review notes.
2. Do not name any other app anywhere in the listing (Guideline 2.3.7). The checker fails if one slips in. Keep "free" out of the name, subtitle, keywords, and screenshots.
3. The privacy and support pages are on shott.duyet.net (see URLs below). Confirm they return 200 before you set the URLs.
4. Create the `oneni.shott.app.pro` in-app purchase first. See the operator checklist in `docs/app-store.md`.

## Name

### Name (limit 30)

```text
Shott – Screenshot Editor
```

Count: 25/30

## Subtitle

### Subtitle (limit 30)

```text
Backdrops for your screenshots
```

Count: 30/30

## Promotional text

You can change this at any time without a new build.

### Promotional text (limit 170)

```text
Open your latest screenshot, add a backdrop, and copy it. Everything stays on your iPhone. No account, no tracking. Anonymous usage stats are optional.
```

Count: 129/170

## Description

### Description (limit 4000)

```text
Shott makes a raw screenshot look finished. Open your latest screenshot, add a backdrop, and copy it. That is the whole loop.

BEAUTIFY
• Put your screenshot on a backdrop: a solid color, a gradient, or, with Shott Pro, a mesh gradient or one of 8 wallpapers.
• Set padding, shadow, inset, and the outer and inner corner radius with sliders.
• Choose the shape of the result: auto, square, 4:5, 9:16, or 16:9.
• Crop freely or lock an aspect. Pinch to zoom up to 16x and check every pixel.
• Undo and redo every change.
• Copy a full-resolution PNG, save it to Photos, or share it.

OPEN FROM ANYWHERE
• Open your latest screenshot with one tap, paste an image, or pick one from Photos or Files.
• Choose Edit in Shott in the share sheet to preview an image and copy it.
• Add the Edit in Shott action to a shortcut to open any image in the editor. Run it from Back Tap or the Action Button.

PRIVATE BY DESIGN
• Everything happens on your iPhone.
• No account. No ads. No tracking. Anonymous usage stats you can turn off.
• Shott asks for access to your photos only when you tap Edit latest screenshot. Saving uses add-only access.

SHOTT PRO
Solid colors, linear gradients, every slider, crop, undo, copy, save, and share work without paying, and nothing is watermarked. Shott Pro is a single in-app purchase with no subscription. It unlocks mesh gradients, the 8 wallpapers, and a default backdrop for every new screenshot.

Shott is a small, focused app and I read every piece of feedback. Tell me what is missing from the support link below.
```

Count: 1520/4000

## Keywords

Words already in the name or subtitle are left out, because Apple indexes them anyway.

### Keywords (limit 100)

```text
gradient,wallpaper,background,crop,border,corner,shadow,beautify,share,photo,shortcuts,paste,copy
```

Count: 97/100

## What's New

Not shown for a first version. Write it for the first update.

## In-app purchase: Shott Pro

Non-consumable, product ID `oneni.shott.app.pro`, USD 9.99, Family Sharing off.

### IAP display name (limit 30)

```text
Shott Pro
```

Count: 9/30

### IAP description (limit 45)

```text
Mesh gradients, wallpapers, default backdrop.
```

Count: 45/45

### IAP review notes (limit 4000)

```text
Non-consumable. Test: Home > gear > Unlock Shott Pro, or open an image > Backdrop > Mesh or any wallpaper > Done > Copy. Unlocks mesh gradients, the 8 wallpapers and Set as Default. Restore Purchases is in Settings and on the paywall. Solid colors, linear gradients, crop, copy, save and share stay free.
```

Count: 304/4000

## URLs and contact

The pages are served from `site/` by Cloudflare Workers static assets (`site/wrangler.jsonc`) and deployed by `.github/workflows/site.yml`.

| Field | Value |
| --- | --- |
| Support URL | `https://shott.duyet.net/support/` |
| Marketing URL | `https://shott.duyet.net/` |
| Privacy Policy URL | `https://shott.duyet.net/privacy/` (same one the app links to in `AppLinks.swift`) |
| Contact email | `me@duyet.net` (set once as `CONTACT_EMAIL` in `site/src/routes.ts`) |
| Copyright | `2026 <your name>` (fill in before you submit) |

## App Privacy

Answer: **Data Collected**, not linked to you, not used for tracking. Tracking: No. Pick **Product Interaction** (Analytics) and **Crash Data** (App Functionality, Analytics). Both are "Not linked to the user".

Why this is true on `main`. The app has no accounts, no ad SDK, and no third-party code. `App/Analytics` sends anonymous events (app opened, editor source, tool, redaction style and scope, backdrop kind, export method, a line-count bucket) and MetricKit crash reports (exception type, signal, termination reason, app version, top binary name) to PostHog. Each carries a random id kept on the device, the app version, build, iOS version and device family. It never sends images, recognized text or file names. Settings has a switch, on by default, that stops sending and clears the queue. The share extension sends nothing. Photos stay on the device. An in-app purchase goes through Apple and gives the developer no personal data. The app bundle's `PrivacyInfo.xcprivacy` declares UserDefaults (reason CA92.1), no tracking, and the two collected types, not linked to the user. The extension's manifest declares no collection. Add a required-reason category there if new code reads file timestamps or disk space.

## Other fields

| Field | Value |
| --- | --- |
| Primary category | Photo & Video |
| Secondary category | Graphics & Design |
| Age rating | 4+ (answer every question No or None) |
| Price | Free, with one in-app purchase |
| Devices | iPhone only (`TARGETED_DEVICE_FAMILY: "1"`, checked in CI) |
| Export compliance | No encryption beyond Apple's (`ITSAppUsesNonExemptEncryption` is NO in the build) |

## App Review notes

Delete line 3 when the SOON tools are finished or hidden.

### App Review notes (limit 4000)

```text
No account or sign-in is needed. No demo mode is needed.

1. Launch Shott. Tap Edit latest screenshot and allow Photos access (asked only at that tap). If the device has no screenshot, use Choose from Photos, Open File, or Paste instead.
2. In the editor tap Backdrop, pick a gradient, then tap Done and Copy. The PNG is on the pasteboard. Save to Photos uses add-only access.
3. Redact and Text appear in the toolbar with a SOON label and do nothing yet.

In-app purchase (Shott Pro, non-consumable, oneni.shott.app.pro):
A. Tap the gear on Home, then Unlock Shott Pro. Or open an image, tap Backdrop, choose Mesh or any wallpaper (lock badge), tap Done, then Copy. The paywall appears.
B. Buy with a sandbox Apple Account. Pro unlocks mesh gradients, the 8 wallpapers, and Set as Default (Backdrop > More menu).
C. Restore Purchases is in Settings and on the paywall.
D. Solid colors, linear gradients, crop, Copy, Save and Share work without Pro.

Extensions: In Photos, share an image and choose Edit in Shott (preview and Copy). In the Shortcuts app, add the Edit in Shott action and run it with an image.

Shott sends anonymous usage counts and crash reports only, never your images, and Settings turns it off.
```

Count: 1176/4000
