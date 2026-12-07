# Third-party notices

Shott ships no third-party assets. Its third-party code is two analytics SDKs, linked into the app and not the share extension. Swift Package Manager fetches them at build time; none is in this repository.

- Firebase Analytics (`firebase-ios-sdk`, Apache License 2.0), with the packages it pulls in: GoogleAppMeasurement, GoogleUtilities and Promises (Apache 2.0) and nanopb (zlib).
- posthog-ios (MIT), with its vendored PLCrashReporter (MIT) and libwebp (BSD 3-Clause).

The wallpapers (`App/Resources/Assets.xcassets/Wallpapers`) are generated art the owner chose. The prompts are in `design/wallpapers/prompts.md`, and `scripts/wallpapers.py` imports the chosen images into the asset catalog. No third-party artwork is used.

The line art in `App/Resources/Assets.xcassets/Doodles` and the mockups in `design/mockups` are original drawings made for Shott. `design/doodles/doodles.py` generates the line art. The mockups name system fonts only, and no font files are in this repository.
