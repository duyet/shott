# App Store setup for Shott

Shott is a one-time paid download. Every feature is open to everyone: there is no in-app purchase, no Pro tier and no paywall. This page lists what the operator must do in App Store Connect. The code side is done.

## Operator checklist

Do these in order. Steps 1 to 3 block everything else.

1. **Paid Apps Agreement.** App Store Connect, Business (Agreements, Tax, and Banking). Accept the Paid Apps Agreement. The Account Holder must do this.
2. **Banking and tax.** Add a bank account and complete the tax forms in the same place. Until the status is Active, a paid app cannot be sold.
3. **Small Business Program.** Enroll at developer.apple.com/app-store/small-business-program to pay the 15% commission instead of 30%. Check the eligibility rules there first.
4. **Price.** On the Shott app, Pricing and Availability, pick the one-time price for the app and the storefronts you ship in.
5. **Privacy.** App Privacy: choose **Data Collected**, with Product Interaction, Other Usage Data, Device ID, Crash Data, Performance Data, Other Diagnostic Data and Coarse Location, not linked to the user and not used for tracking (details in `docs/launch/app-store.md`). Other Diagnostic Data is there because Firebase Installations and the crash library inside posthog-ios declare it in their own manifests. Shott has no accounts. It sends anonymous usage counts and crash reports that Settings turns off.
6. **Privacy policy and support URLs.** Cloudflare Workers serves them from `site/` (`site/wrangler.jsonc`, deployed by `.github/workflows/site.yml`). Privacy: `https://shott.duyet.net/privacy/`. Support: `https://shott.duyet.net/support/`. Marketing: `https://shott.duyet.net/`. The app links to the same URLs from `App/Store/AppLinks.swift`. Terms: `https://shott.duyet.net/terms/`. Check they return 200, then set them under App Information and the version page.
7. **Device family and privacy manifests.** The app and the action extension run on iPhone and iPad (`TARGETED_DEVICE_FAMILY: "1,2"`), and both bundles carry `PrivacyInfo.xcprivacy`. CI fails the device build if either is wrong.
   - **iPad screenshots are required before review.** An app that runs on iPad needs at least one 13-inch iPad screenshot in the listing: 2064 x 2752 or 2048 x 2732 pixels, portrait, or the same sizes turned for landscape. App Store Connect will not submit the version without them.
   - `scripts/appstore_screens.py` composes the 13-inch iPad set (`docs/launch/appstore/ipad-13`, 2064 x 2752) next to the iPhone sets, with the same slides drawn in an iPad. Its captures are the "iPad Store ..." files of CI's iPad pass (`IPadTests`), which runs on the 13-inch iPad Pro simulator; the "Pick an iPad simulator" step logs the name it chose. `scripts/asc_assets.py` uploads it as `APP_IPAD_PRO_3GEN_129` with the iPhone sets. Run it once the version with the iPad build is prepared, never while a version waits in App Review.
8. **Submit.** Add the build to the version page and submit it for review.
