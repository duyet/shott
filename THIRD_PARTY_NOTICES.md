# Third-party notices

Shott ships no third-party assets. Its one third-party code dependency is Firebase Analytics (`firebase-ios-sdk`, Apache License 2.0), linked into the app and not the share extension, with the packages it pulls in: GoogleAppMeasurement, GoogleUtilities, nanopb and Promises, each under its own license (Apache 2.0, or zlib for nanopb). Swift Package Manager fetches them at build time; none is in this repository.

The wallpapers (`App/Resources/Assets.xcassets/Wallpapers`) are generated art the owner chose. The prompts are in `design/wallpapers/prompts.md`, and `scripts/wallpapers.py` imports the chosen images into the asset catalog. No third-party artwork is used.

The line art in `App/Resources/Assets.xcassets/Doodles` and the mockups in `design/mockups` are original drawings made for Shott. `design/doodles/doodles.py` generates the line art. The mockups name system fonts only, and no font files are in this repository.
