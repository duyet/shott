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

- Free: solid colors, linear gradients, every backdrop slider, crop, pixelate, erase, text hide, OCR and QR, Copy, Save, Share, the share-sheet extension. No watermark.
- Pro: mesh gradients, image backdrops (bundled wallpapers and your own photo), Set as default, and the future tools (combine, resize, overlays, annotations).

Pro swatches stay visible with a lock badge. Tapping one previews it on the canvas. The paywall appears when the user taps Copy, Save or Share with a Pro backdrop applied. Set as Default shows it too.

## Operator checklist

Do these in order. Steps 1 to 3 block everything else.

1. **Paid Apps Agreement.** App Store Connect, Business (Agreements, Tax, and Banking). Accept the Paid Apps Agreement. The Account Holder must do this.
2. **Banking and tax.** Add a bank account and complete the tax forms in the same place. Until the status is Active, the product cannot be approved or sold.
3. **Small Business Program.** Enroll at developer.apple.com/app-store/small-business-program to pay the 15% commission instead of 30%. Check the eligibility rules there first.
4. **Create the IAP.** App Store Connect, the Shott app, Monetization, In-App Purchases, add a Non-Consumable with the values in the Product table. Leave Family Sharing off. Apple does not let you turn it off again after enabling it.
5. **Localize the IAP.** Display name `Shott Pro`. Description: "Mesh gradients, image backdrops, a default backdrop and every future tool. One-time purchase." Set availability to all storefronts you ship in.
6. **Review screenshot.** Upload a screenshot of the paywall (Settings, Unlock Shott Pro, or tap Copy with a Pro swatch selected). Add a review note: "Pro unlocks mesh gradients and image backdrops. Select any lock-badged swatch in the Backdrop panel, then tap Copy."
7. **Privacy.** App Privacy: choose **Data Not Collected**. Shott has no accounts, analytics or network calls of its own. Purchases go through Apple.
8. **Privacy policy URL.** Set it under App Information. The app links to `https://shott.oneni.vn/privacy`, a placeholder constant in `App/Store/AppLinks.swift`. Publish a page there, or change the constant, before you submit.
9. **Submit.** The first IAP must ship with an app version. On the version page, add `oneni.shott.app.pro` under In-App Purchases and Subscriptions, then submit both for review. The IAP status must be Ready to Submit.

## Refunds

Apple handles refunds. There is no developer action and no refund API call on our side.

- In the app, Settings shows **Request a refund** only while Pro is owned. It opens Apple's own refund sheet for the Pro transaction.
- Apple reviews each request. Customers in the EU and UK can withdraw within 14 days. Do not promise a refund in the UI or the listing.
- When a refund is granted, Apple revokes the transaction. The app relocks Pro when it next checks entitlements, which happens at launch and whenever a transaction update arrives.

## Test locally

- Run the Shott scheme in Xcode. It uses `Config/Shott.storekit`, so purchases need no sandbox account. Use Debug, StoreKit, Manage Transactions to refund or revoke.
- `PurchaseStoreTests` buy, refund and restore against the same file with StoreKitTest.
- Before release, buy once with a sandbox Apple Account on a TestFlight build.
