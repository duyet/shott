# Shott

iPhone app that beautifies and redacts screenshots. Swift 6, iOS 26, SwiftUI, Apple frameworks only.

- There is no Mac on the dev machine. GitHub Actions is the compiler: push a PR and read the CI run. The Xcode project is generated from `project.yml` (`xcodegen generate`).
- Semantic commits (`feat(scope):`, `fix(scope):`, `ci:`, `docs:`). release-please reads them.
- Agents never merge `chore(main): release` PRs and never push `v0.1.*` tags.
- Public repo: never commit secrets, signing files, or `.env`. Keep CI fast (one job, PR-only), and batch commits per PR.
- Zero third-party dependencies.
- Shipping steps: docs/testflight.md.
