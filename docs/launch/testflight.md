# TestFlight copy for Shott

Paste each block into App Store Connect, under the app's TestFlight tab. Run `python3 scripts/launch_copy_check.py` after you edit a block.

The public link is `https://testflight.apple.com/join/6Abrt6K6`. It goes live after Apple approves the first external build. Do not post it before then.

## Beta App Description

Set once per app, under Test Information.

### Beta App Description (limit 4000)

```text
Shott turns a raw iPhone screenshot into something you are happy to share. Open your latest screenshot, add a backdrop, and copy it.

I built Shott for myself because I wanted a quick, private screenshot editor on my iPhone. I would like your help making it good for you too.

What works in this beta
• Open your latest screenshot, paste an image, or pick one from Photos.
• Add a backdrop: solid colors, 18 gradients (linear or mesh), and 8 wallpapers with blur.
• Adjust padding, shadow, inset, and corner radius. Choose auto, square, 4:5, 9:16, or 16:9.
• Crop, zoom up to 16x, undo, and redo.
• Copy a full-resolution PNG, save to Photos, or share it.
• Edit in Shott in the share sheet (preview and copy) and as a Shortcuts action.

What is not ready yet
• Redact and Text show a SOON label. They are next: pixelate, erase, hide text, copy text, and read QR codes.
• Editing inside the share sheet.
• Shott Pro. Everything is unlocked in this beta.

Privacy
Everything happens on your iPhone. There is no account and no tracking. Anonymous usage stats and crash reports are on by default and Settings turns them off. Shott asks for access to your photos only when you tap Edit latest screenshot. Saving uses add-only access.

Thank you for testing. Tell me what feels slow, confusing, or missing.
```

Count: 1229/4000

## What to Test

For build 0.1.3. The TestFlight workflow fills this field from the changelog. Replace that text with this block for the first external build.

### What to Test (limit 4000)

```text
Thanks for testing Shott. Please try these, in this order.

1. Open Shott and tap Edit latest screenshot. Allow Photos access when asked. Your newest screenshot should open in the editor.
2. Tap Backdrop. Try a gradient, a solid color, and a wallpaper. Move the Backdrop, Shadow, and Radius sliders.
3. Try Mesh and Linear on a gradient. Try the Aspect options.
4. Tap Done, then Copy. Open Messages or Notes and paste. Check that the image is sharp and full size.
5. Tap Crop and pick an aspect. Pinch to zoom in on the canvas. Use Undo and Redo.
6. Tap Save and check the image in Photos. Try Share too.
7. In Photos, share an image and choose Edit in Shott. You should see a preview and a Copy button.
8. In the Shortcuts app, add the Edit in Shott action to a shortcut and run it with an image.
9. Back on the home screen, try Paste and Photos.

Not ready yet, so no need to report them: the Redact and Text tools (labelled SOON), editing in the share sheet, and Shott Pro.

What I most want to know
• Is anything slow, or does a slider stutter?
• Where did you get stuck or guess what a control does?
• Which backdrop did you use most, and what is missing?
• Did the latest screenshot ever fail to open?

Include your iPhone model and iOS version if something breaks.
```

Count: 1272/4000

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
No account or sign-in is needed. Open the app, tap Edit latest screenshot, and allow Photos access. Tap Backdrop, then Done, then Copy. Photos access is requested only at that tap. Saving uses add-only access. If the device has no screenshot, use Photos or Paste instead. The Redact and Text tools show a SOON label and do nothing yet.
```

Count: 335/4000

## Public link settings

1. Create an external group named `Public beta`.
2. Add the build and send it to Beta App Review.
3. After approval, enable the public link and set a tester limit. Start with 100.
4. Leave the criteria filters off, so any iPhone on iOS 26 or later can join.
5. Paste the link into the posts in `posts.md`.

Shott needs iOS 26, so say so in every post. A tester on an older iOS sees a message in TestFlight and cannot install.
