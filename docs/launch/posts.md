# Launch posts for Shott

These are my own posts, so they are written in first person. Every post has the TestFlight link and asks for feedback. In the X thread, that means posts 1 and 5. The link goes live after Apple approves the first external build. Post nothing before it opens in a browser.

Run `python3 scripts/launch_copy_check.py` after you edit a block. X counts every URL as 23 characters, and the checker does the same.

The posts only claim what is on `main` at `d4c86a1`. When a feature ships or changes, update the "what works" lines before you post.

## Art to attach

| Post | File |
| --- | --- |
| X post 1 | `docs/launch/art/social-card-1200x630.png` |
| X post 2 | `docs/launch/art/hero-1600x900.png` |
| X post 5, Reddit, Threads | `docs/launch/art/join-beta-1080.png` |
| Instagram or Threads image post | `docs/launch/art/instagram-1080x1350.png` |
| LinkedIn, Show HN, Product Hunt gallery | `docs/launch/art/hero-1600x900.png` |

## X thread

Five posts. The link is in posts 1 and 5.

### X post 1 (limit 280, x)

```text
I wanted a quick, private screenshot editor on my iPhone. So I built one for myself. It is called Shott, and the beta is open. Join me to test it and tell me what to fix.

https://testflight.apple.com/join/6Abrt6K6
```

Count: 195/280

### X post 2 (limit 280, x)

```text
What it does today. Open your latest screenshot, add a backdrop, tap Copy. Paste it anywhere as a full-resolution PNG. Emails, phone and card numbers are hidden for you when it opens.

I wanted that loop to take seconds.
```

Count: 220/280

### X post 3 (limit 280, x)

```text
The backdrop panel has 18 gradients (linear or mesh), 8 wallpapers, solid colors, shadow, inset, corner radius, and five aspect ratios. Crop, undo, and pinch to zoom up to 16x are in too.
```

Count: 187/280

### X post 4 (limit 280, x)

```text
Everything runs on your iPhone. No account, no tracking across apps, and anonymous usage stats you can turn off. Shott asks for your photos only when you tap Edit latest.

You can also blur, pixelate or erase anything else, copy text, and read QR codes.
```

Count: 253/280

### X post 5 (limit 280, x)

```text
Beta needs iOS 26. It is free, and the code is public at github.com/duyet/shott. Tell me what feels slow, confusing, or missing. A reply here works, or send feedback from TestFlight.

https://testflight.apple.com/join/6Abrt6K6
```

Count: 207/280

## Threads

### Threads post (limit 500)

```text
I wanted a quick, private screenshot editor on my iPhone, so I built Shott for myself.

Open your latest screenshot, add a backdrop, hide what is private, copy it. Gradients, wallpapers, shadow, crop, and a full-resolution PNG. All on device, no account.

The beta is open on TestFlight (iOS 26). Join me, try it, and tell me what to fix.

https://testflight.apple.com/join/6Abrt6K6
```

Count: 382/500

## LinkedIn

### LinkedIn post (limit 3000)

```text
I built an iPhone app for myself, and now I need testers.

I wanted to make a raw screenshot presentable in seconds. I could not find that speed on iOS, so I built Shott.

Today you can open your latest screenshot, put it on a gradient or wallpaper backdrop, adjust the shadow and corner radius, crop it, and copy a full-resolution PNG. Shott hides emails, phone and card numbers when a screenshot opens, and you can blur, pixelate or erase anything else. It also copies text and reads QR codes.

Some choices I made on purpose.
• Everything runs on the phone. There is no account and no tracking across apps, and anonymous usage stats are optional.
• It asks for your photos only when you tap Edit latest.
• It uses Apple frameworks only, with no third-party code. The repo is public: github.com/duyet/shott

It is free during the beta. The beta needs iOS 26.

Join me to test it and tell me what to fix. I read every message.

https://testflight.apple.com/join/6Abrt6K6
```

Count: 971/3000

## Reddit

Check each subreddit's sidebar before you post. I could not open Reddit from this machine, so the rules below come from third-party summaries and need a check.

- r/iOSApps. Reported rules: one app post per developer every 30 days, the developer flair, say that you made the app, and use an App Store or TestFlight link only. Posts with a free tier do better than paywalled ones.
- r/apple. Reported rule: developers may promote an app only in a self-post on Sunday (California time). Read the wiki rules first and message the mods if you are unsure.

Join both subreddits and comment on other people's posts for a while before you post.

### r/iOSApps title (limit 300)

```text
I built Shott, a free iPhone screenshot beautifier, and I am looking for beta testers
```

Count: 85/300

### r/iOSApps post (limit 6000)

```text
Disclosure: I am the developer.

I wanted a quick, private screenshot editor on my iPhone, so I built Shott for myself. It is in TestFlight now and I would like your feedback.

What works today:
• Open your latest screenshot, paste an image, or pick one from Photos.
• Backdrops: solid colors, 18 gradients (linear or mesh), 8 wallpapers with blur.
• Sliders for padding, shadow, inset, and corner radius. Five aspect ratios.
• Crop, zoom to 16x, undo and redo.
• Copy a full-resolution PNG, save to Photos, or share.
• Private details are hidden when a screenshot opens. Drag to blur, pixelate, fill or erase anything else.
• Copy text and read QR codes.
• Edit in Shott from the share sheet, and a Shortcuts action.

Privacy: everything runs on the device. No account, no tracking across apps, anonymous usage stats you can turn off. It asks for photo access only when you tap Edit latest.

The beta is free and has every feature. The release will be a one-time paid download, with no subscription and no in-app purchase.

It needs iOS 26. The code is public: github.com/duyet/shott

TestFlight: https://testflight.apple.com/join/6Abrt6K6

What would make you use this over the share sheet and Markup? I read every reply.
```

Count: 1223/6000

### r/apple title (limit 300)

```text
I built Shott, an iPhone screenshot beautifier, because I missed a Mac tool on iOS. Beta testers welcome.
```

Count: 105/300

### r/apple post (limit 6000)

```text
Disclosure: I am the developer. This is a self-post.

I wanted to make a raw screenshot presentable in seconds. Nothing on iPhone felt that fast to me, so I built Shott for myself.

You open your latest screenshot, add a backdrop (gradient, mesh, wallpaper, or a solid color), adjust shadow and corner radius, crop, and copy a full-resolution PNG. It hides private details when a screenshot opens, and it copies text and reads QR codes.

It is built with SwiftUI and Apple frameworks only, for iOS 26. Everything runs on device, and there is no account and no tracking across apps. The repo is public: github.com/duyet/shott

The beta is free on TestFlight: https://testflight.apple.com/join/6Abrt6K6

I would like to know what feels slow, confusing, or missing. Reply here or send feedback from TestFlight.
```

Count: 807/6000

## Show HN

### Show HN title (limit 80)

```text
Show HN: Shott, a screenshot beautifier for iPhone (TestFlight beta)
```

Count: 68/80

### Show HN first comment (limit 2000)

```text
Hi HN. I wanted a quick, private screenshot editor on my iPhone. I could not find one, so I built Shott for myself.

You open your latest screenshot, put it on a backdrop, and copy a full-resolution PNG. The backdrop has solid, linear, and mesh fills, wallpapers with blur, shadow, inset, two corner radii, and five aspect ratios. There is crop, 16x zoom, and undo.

Some details that may interest you. It is Swift 6 and SwiftUI with Apple frameworks only, so no dependencies. One renderer produces both the preview and the export, so they cannot drift. The document is a value type, and undo is a stack of snapshots that share one source image. I do not own a Mac. GitHub Actions macOS runners compile it and ship it to TestFlight.

Redaction and OCR are in. Shott hides private details when a screenshot opens, using Vision on device. A redaction is burned in when you export, and erase fills from the edges, so the hidden pixels are not in the file.

Everything runs on device. There is no account and no tracking across apps. The only network traffic is anonymous usage stats and crash reports, which Settings turns off. It needs iOS 26.

Source: https://github.com/duyet/shott
TestFlight: https://testflight.apple.com/join/6Abrt6K6

I would like feedback on the first minute of use, and on what you reach for that is missing.
```

Count: 1330/2000

## Product Hunt

### Product Hunt tagline (limit 60)

```text
Beautiful iPhone screenshots in a few taps
```

Count: 42/60

### Product Hunt description (limit 260)

```text
Open your latest screenshot, add a backdrop, and copy it. Gradients, wallpapers, shadow, crop, and a full-resolution PNG. Everything runs on your iPhone, with no account and no tracking across apps. Try the beta and tell me what to fix.
```

Count: 236/260

### Product Hunt first comment (limit 1500)

```text
Hi, I am the maker. I wanted a quick, private screenshot editor on my iPhone. So I built Shott for myself.

Today it can open your latest screenshot, paste an image, or pick one from Photos. You add a backdrop (solid, gradient, mesh, or wallpaper), adjust shadow and corner radius, crop, and copy a full-resolution PNG. It hides private details when a screenshot opens, blurs or erases anything else, and copies text and QR codes. It also has a Shortcuts action and a share sheet action.

Everything runs on device. No account, no tracking across apps, anonymous usage stats you can turn off. The beta is free and has every feature. The release will be a one-time paid download. The beta needs iOS 26, and the code is public at github.com/duyet/shott.

Join the beta: https://testflight.apple.com/join/6Abrt6K6

What is the first thing you would change?
```

Count: 853/1500
