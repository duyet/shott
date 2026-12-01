# Shott

Shott is an iPhone app that makes a raw screenshot presentable in a few taps: open the latest screenshot, add a backdrop, redact, and copy it. It is an early scaffold. The editor is not built yet.

## Build

There is no Xcode on the main dev machine, so GitHub Actions is the compiler. On a Mac:

```bash
brew install xcodegen
xcodegen generate
open Shott.xcodeproj
```

Shipping to TestFlight is described in [docs/testflight.md](docs/testflight.md).
