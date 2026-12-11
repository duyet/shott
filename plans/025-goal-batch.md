# Plan 025: The 2026-12-09 goal batch

The owner's goal on 2026-12-09, broken into numbered items. The swarm manager (main session) keeps the Status column
true as work lands. Evidence: the `ui-screenshots` of CI run 48012964455 (main at `13e47ed`).

| # | Item | Evidence | Owner | Status |
|---|------|----------|-------|--------|
| 1 | Arrow is missing from the tool bar: since 0.1.24 it is a mode inside Draw, whose symbol (`pencil.tip.crop.circle`) does not say "arrow" | `1-Editor.png`, `Draw-pen.png` | toolbar | done `a1d610a` |
| 2 | Text is on the bar only as an unlabeled "Aa", and no tool has a name under it, so testers miss tools | `1-Editor.png`, `iPad-Canvas-light.png` | toolbar | done `a1d610a` |
| 3 | The in-use mark is a full pastel disc behind the symbol, which reads as "selected"; the owner wants a dot, and the open tool needs its own state | `2-Label-added.png` | toolbar | done `a1d610a` |
| 4 | UI/UX redesign pass by Fable: tool bar, top bar, panels, dark page | spec `docs/design/editor-redesign.md` | Fable | done: spec `6bf4d75`, built `a1d610a`, `8fefc5e` |
| 5 | Lines, arrows and notes are clipped to the screenshot; they must go on the backdrop too | `Renderer.render` draws marks on the redacted shot before the backdrop | canvas-marks | done `59626cf` |
| 6 | The size label in the top bar is cut to "1179 × 25..." on iPhone | `1-Editor.png`, `Large-text-Editor.png` | toolbar | done `a1d610a` |
| 7 | Issue #18: the dark page reads near-black | issue #18 | Fable spec | done `8fefc5e` |
| 8 | Release v0.1.25 (privacy fix) to TestFlight | PR #33 | manager | done: build 25 uploaded |
| 9 | Release the batch as v0.1.26 once main CI is green | | manager | done: v0.1.26 shipped, then through v0.1.31 (#45) |
| 10 | CI wall time is about 53 min (build 9, UI 22.5, iPad switch 3.5 + 8, device build 3.7); no SwiftPM or xcodegen cache | run 48012964455 | ci | done `fc37033` (SwiftPM and XcodeGen cache, iPad boot after the iPhone tests) |
| 11 | The release PR's CI run ends "action_required" and never runs | runs 48013004361, 47905847557 | ci | done `fc37033` (CI is dispatched on the release branch) |
| 12 | No report of the app's size; `Assets.xcassets` (7.8 MB) is a source of both the app and the share extension | `project.yml` | ci + size | done `5c964bd` (wallpapers 7.6 MB → 3.5 MB, shipped once); size report `fc37033` (CI step "App size") |
| 13 | TestFlight feedback reaches issues only when someone dispatches `feedback.yml` by hand | `feedback.yml` | ci | done `fc37033` (`feedback.yml` runs every 6 h) |
| 14 | Analytics cannot say which marks people add (arrow, line, note) or whether they go on the backdrop | `docs/analytics.md` | canvas-marks, toolbar | done `59626cf` (`mark_added`), `a1d610a` (`tool_opened` arrow) |
| 15 | Audit: defects found by a read-only pass over the editor, engine and shell | `plans/025-audit.md` | audit | done: A5, A6, A13, A14 `15db49d`; A9, A10, A11, A15 `a1d610a`; A1, A2, A7 `27ed06f`; A3, A4, A8 `f022568`; A12 rejected (Done accepts the shown backdrop) |
| 16 | Site copy and captures match the new tool bar and marks on the backdrop, then deploy | `site/` | manager | copy done `e9186e9`; captures follow `screens.yml` |
| 17 | App Store Connect screenshots and copy follow the build once v0.1.26 has uploaded | `appstore.yml` | manager | done (`appstore.yml` runs for each build; last run 48695089744) |
| 18 | Moving a note, arrow, line or box: the border follows the finger but the content trails it (a full preview render per touch move) | owner, 2026-12-09 | live-drag | done `b146804`, shipped in v0.1.27 |
| 19 | Type a note's words directly on the picture, in place, not in a field above the keyboard (owner, 2026-12-09; replaces the AGENTS.md "never typed on the canvas" rule) | owner | inline-text | done `00be34a`, shipped in v0.1.27 |
