# Plan 025: The 2026-12-09 goal batch

The owner's goal on 2026-12-09, broken into numbered items. The swarm manager (main session) keeps the Status column
true as work lands. Evidence: the `ui-screenshots` of CI run 48012964455 (main at `13e47ed`).

| # | Item | Evidence | Owner | Status |
|---|------|----------|-------|--------|
| 1 | Arrow is missing from the tool bar: since 0.1.24 it is a mode inside Draw, whose symbol (`pencil.tip.crop.circle`) does not say "arrow" | `1-Editor.png`, `Draw-pen.png` | toolbar | open |
| 2 | Text is on the bar only as an unlabeled "Aa", and no tool has a name under it, so testers miss tools | `1-Editor.png`, `iPad-Canvas-light.png` | toolbar | open |
| 3 | The in-use mark is a full pastel disc behind the symbol, which reads as "selected"; the owner wants a dot, and the open tool needs its own state | `2-Label-added.png` | toolbar | open |
| 4 | UI/UX redesign pass by Fable: tool bar, top bar, panels, dark page | spec `docs/design/editor-redesign.md` | Fable | open |
| 5 | Lines, arrows and notes are clipped to the screenshot; they must go on the backdrop too | `Renderer.render` draws marks on the redacted shot before the backdrop | canvas-marks | open |
| 6 | The size label in the top bar is cut to "1179 × 25..." on iPhone | `1-Editor.png`, `Large-text-Editor.png` | toolbar | open |
| 7 | Issue #18: the dark page reads near-black | issue #18 | Fable spec | open |
| 8 | Release v0.1.25 (privacy fix) to TestFlight | PR #33 | manager | merged, uploading |
| 9 | Release the batch as v0.1.26 once main CI is green | | manager | open |
| 10 | CI wall time is about 53 min (build 9, UI 22.5, iPad switch 3.5 + 8, device build 3.7); no SwiftPM or xcodegen cache | run 48012964455 | ci | open |
| 11 | The release PR's CI run ends "action_required" and never runs | runs 48013004361, 47905847557 | ci | open |
| 12 | No report of the app's size; `Assets.xcassets` (7.8 MB) is a source of both the app and the share extension | `project.yml` | ci + size | open |
| 13 | TestFlight feedback reaches issues only when someone dispatches `feedback.yml` by hand | `feedback.yml` | ci | open |
| 14 | Analytics cannot say which marks people add (arrow, line, note) or whether they go on the backdrop | `docs/analytics.md` | canvas-marks, toolbar | open |
| 15 | Audit: defects found by a read-only pass over the editor, engine and shell | `plans/025-audit.md` | audit | open |
| 16 | Site copy and captures match the new tool bar and marks on the backdrop, then deploy | `site/` | manager | open |
| 17 | App Store Connect screenshots and copy follow the build once v0.1.26 has uploaded | `appstore.yml` | manager | open |
