# App Store setup for Shott Pro

Shott is free to download. One non-consumable in-app purchase, **Shott Pro**, unlocks the Pro features for good. This page lists what the operator must do in App Store Connect. The code side is done.

## Product

| Field | Value |
| --- | --- |
| Type | Non-consumable |
| Product ID | `oneni.shott.app.pro` |
| Reference name | Shott Pro |
| Price | USD 9.99 (pick the 9.99 price point; Apple derives other storefronts) |
| Family Sharing | Off |
| Trial or subscription | None |

The same ID is hard-coded in `App/Store/PurchaseStore.swift` and declared in `Config/Shott.storekit`. Change all three together.

## What is free and what is Pro

- Free: solid colors, linear gradients, every backdrop slider, crop, Copy, Save, Share, the share-sheet extension. No watermark.
- Pro: mesh gradients, the 8 bundled wallpapers, and Set as default. Do not promise anything else in the paywall, the IAP text, or the listing until it ships.

Pro swatches stay visible with a lock badge. Tapping one previews it on the canvas. The paywall appears when the user taps Copy, Save or Share with a Pro backdrop applied. Set as Default shows it too.

## Operator checklist

Do these in order. Steps 1 to 3 block everything else.

1. **Paid Apps Agreement.** App Store Connect, Business (Agreements, Tax, and Banking). Accept the Paid Apps Agreement. The Account Holder must do this.
2. **Banking and tax.** Add a bank account and complete the tax forms in the same place. Until the status is Active, the product cannot be approved or sold.
3. **Small Business Program.** Enroll at developer.apple.com/app-store/small-business-program to pay the 15% commission instead of 30%. Check the eligibility rules there first.
4. **Create the IAP.** App Store Connect, the Shott app, Monetization, In-App Purchases, add a Non-Consumable with the values in the Product table. Leave Family Sharing off. Apple does not let you turn it off again after enabling it.
5. **Localize the IAP.** Display name `Shott Pro`. Description (45 characters max): "Mesh gradients, wallpapers, default backdrop." Set availability to all storefronts you ship in.
6. **Review screenshot.** Run `scripts/asc_assets.py iap`. It uploads `docs/launch/appstore/iap-review.png`, the paywall as the UI tests capture it. Add a review note: "Pro unlocks mesh gradients, the 8 wallpapers and Set as Default. Select any lock-badged swatch in the Backdrop panel, then tap Copy."
7. **Privacy.** App Privacy: choose **Data Collected**, with Product Interaction and Crash Data, not linked to the user and not used for tracking (details in `docs/launch/app-store.md`). Shott has no accounts. It sends anonymous usage counts and crash reports that Settings turns off. Purchases go through Apple.
8. **Privacy policy and support URLs.** Cloudflare Workers serves them from `site/` (`site/wrangler.jsonc`, deployed by `.github/workflows/site.yml`). Privacy: `https://shott.duyet.net/privacy/`. Support: `https://shott.duyet.net/support/`. Marketing: `https://shott.duyet.net/`. The app links to the same URLs from `App/Store/AppLinks.swift`. Terms: `https://shott.duyet.net/terms/`. Check they return 200, then set them under App Information and the version page.
9. **Device family and privacy manifests.** The build is iPhone only and both bundles carry `PrivacyInfo.xcprivacy`. CI fails the device build if either is wrong. Do not add iPad screenshots.
10. **Submit.** The first IAP must ship with an app version. On the version page, add `oneni.shott.app.pro` under In-App Purchases and Subscriptions, then submit both for review. The IAP status must be Ready to Submit.

## Refunds

Apple handles refunds. There is no developer action and no refund API call on our side.

- In the app, Settings shows **Request a refund** only while Pro is owned. It opens Apple's own refund sheet for the Pro transaction.
- Apple reviews each request. Customers in the EU and UK can withdraw within 14 days. Do not promise a refund in the UI or the listing.
- When a refund is granted, Apple revokes the transaction. The app relocks Pro when it next checks entitlements, which happens at launch and whenever a transaction update arrives.

## Test locally

- Run the Shott scheme in Xcode. It uses `Config/Shott.storekit`, so purchases need no sandbox account. Use Debug, StoreKit, Manage Transactions to refund or revoke.
- `PurchaseStoreTests` buy, refund and restore against the same file with StoreKitTest.
- Before release, buy once with a sandbox Apple Account on a TestFlight build.
