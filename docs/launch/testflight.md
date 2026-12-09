> Shott is now on the App Store: https://apps.apple.com/app/id6841496062. This page is about the beta program that ran before launch.

# TestFlight copy for Shott

Paste each block into App Store Connect, under the app's TestFlight tab. Run `python3 scripts/launch_copy_check.py` after you edit a block.

The public link is `https://testflight.apple.com/join/6Abrt6K6`. It goes live after Apple approves the first external build. Do not post it before then.

## Beta App Description

Set once per app, under Test Information. `scripts/asc_metadata.json` (`testFlight.localization.description`) holds the same text and `appstore.yml` pushes it.

### Beta App Description (limit 4000)

```text
Shott turns a raw screenshot into something you are happy to share. Pick a screenshot, add a backdrop, hide what is private, and copy it.

I built Shott for myself because I wanted a quick, private screenshot editor on my phone. I would like your help making it good for you too.

What works in this beta
• Runs on iPhone, upright or on its side, and on iPad in every orientation and window size.
• Paste an image, or pick one from Photos or Files.
• Add a backdrop: solid colors, 18 gradients (linear or mesh), 12 wallpapers, or your own photo.
• Adjust padding, shadow, inset, and corner radius. Choose auto, square, 4:5, 9:16, or 16:9.
• Private details (emails, phone and card numbers, codes, keys) are hidden as soon as a screenshot opens.
• Drag on the image to hide something: Blur, Pixelate, Redact or Erase, just the words or the whole area, in the color and strength you pick.
• Draw with a pen, a see-through marker or an eraser, and draw arrows in four styles, with a color, a width and a bend.
• Add up to six screenshots to one edit with +, laid out on one backdrop as a row, column, grid or cascade, and copy them as one picture.
• Add text notes in four looks, with a font and a color. A note starts as a placeholder to edit later, and its corner sizes it as big as the picture.
• Hold on a word to copy the text around it, with Join lines and Open link, or on a QR code to read it.
• Crop, zoom up to 16x, undo, and redo.
• Copy a full-resolution PNG, save to Photos, or share it.
• Edit in Shott from the share sheet, with the full editor.

Privacy
Your images never leave your device. There is no account and no tracking across apps. Shott asks before it sends anonymous usage counts and crash reports, and Settings changes the answer.

Thank you for testing. Tell me what feels slow, confusing, or missing.
```

Count: 1826/4000

## What to Test

For build 0.1.24 or later. The TestFlight workflow fills this field from the changelog. Replace that text with this block for the first external build.

### What to Test (limit 4000)

```text
Thanks for testing Shott. Please try these, in this order.

1. Open Shott and tap Photos or Files, then pick a screenshot. It should open in the editor, and no permission prompt should appear.
2. If the screenshot shows an email, a phone or card number, a code or a key, it should already be blurred. Tap Hide, then Find private, to look again.
3. Drag over something on the image to hide it. On the bar next to the box, switch Text or Area. Tap the button beside the switch for Blur, Pixelate, Redact or Erase, a color and the strength. Hold a color for more colors.
4. Tap Backdrop. Try a gradient, a solid color, a wallpaper and your own photo. Move the sliders and try the Aspect options.
5. Tap Done, then Copy. Open Messages or Notes and paste. Check that the image is sharp and full size, and that what you hid is hidden.
6. Hold a finger on a word in the image to copy its text. Try a QR code.
7. Tap Text. A note that says Text appears on the picture. Tap it, type, then tap the check mark. Try the four looks, the fonts and the size, and drag the note's corner to size and turn it, as big as the picture.
8. Tap Draw. Try the Pen, the Marker over some words and the Eraser. Tap Arrow and drag to point at something. Tap a line or an arrow to move, recolor or delete it. Drag one off the screenshot onto the backdrop. A dot shows under each tool the edit uses.
9. With a screenshot open, tap + beside the Recent stack and pick up to five more, six in all. Tap each in the strip and hide something on it. Try Row, Column, Grid and Cascade, the gap, and Same size. Copy and check that all of them are in one picture.
10. Tap Crop and pick an aspect. Pinch to zoom in on the canvas. Use Undo and Redo.
11. Use the export button at the top right to save to Photos and to share.
12. In Photos, share an image and choose Edit in Shott. The full editor should open in the sheet.
13. In the Shortcuts app, add the Edit in Shott action to a shortcut and run it with an image.
14. In Settings (the gear on Home), try Save to Photos on Copy and Keep editing after Copy.
15. On an iPad, turn it and resize the window. Open the editor in each size.

What I most want to know
• Is anything slow, or does a slider stutter?
• Where did you get stuck or guess what a control does?
• Did Shott hide something it should not, or miss something private?
• Which backdrop did you use most, and what is missing?
• Did adding several screenshots, or drawing, feel slow or lose anything?
• Did a screenshot ever fail to open from Photos or Files?

Include your iPhone or iPad model and iOS version if something breaks.
```

Count: 2453/4000

## How testers send feedback

Put this on the tester welcome screen or in your invite message.

### Feedback instructions (limit 1500)

```text
Two ways to send feedback from TestFlight:

1. In Shott, take a screenshot. Tap the thumbnail that appears, then tap Share Beta Feedback. Draw on the screenshot if it helps, write what you saw, and send it.
2. Open the TestFlight app, tap Shott, then tap Send Beta Feedback.

If Shott crashes, TestFlight asks whether you want to send a note with the crash report. Please say yes and add what you were doing.

You can also open an issue at https://github.com/duyet/shott/issues. Reply in the thread where you found the link if you prefer.
```

Count: 538/1500

## Beta App Review information

Apple reviews the first build that goes to external testers. Fill these before you submit.

| Field | Value |
| --- | --- |
| Feedback email | `<your email>` |
| Marketing URL | `https://shott.duyet.net/` |
| Privacy Policy URL | `https://shott.duyet.net/privacy/` |
| Sign-in required | No |
| Contact | `<your name, phone, email>` |

### Review notes (limit 4000)

```text
No account or sign-in is needed. Open the app, tap Photos or Files, and pick a screenshot. Neither needs a permission prompt. Saving uses add-only access. A screenshot opens with common private details (emails, phone and card numbers, codes, keys) already blurred. This is intended, and Settings turns it off. Tap Backdrop, then Done, then Copy.
```

Count: 345/4000

## Public link settings

1. Create an external group named `Public beta`.
2. Add the build and send it to Beta App Review.
3. After approval, enable the public link and set a tester limit. Start with 100.
4. Leave the criteria filters off, so any iPhone on iOS 26 or later can join.
5. Paste the link into the posts in `posts.md`.

Shott needs iOS 26, so say so in every post. A tester on an older iOS sees a message in TestFlight and cannot install.
