# Plan 024: Every module boundary carries the right shape, and the three that do not are reshaped

> **Executor instructions**: Follow this plan step by step. Run every verification and confirm the expected
> result before the next step. If anything in "STOP conditions" occurs, stop and report. Do not improvise.
> The swarm manager maintains `plans/README.md`; report your result to the manager.
>
> **Drift check (run first)**: `git diff --stat bc7bbed..HEAD -- ShottKit App ShottAction`
> If an in-scope file changed since this plan was written, compare the "Current state" excerpts with the live
> code first. A mismatch is a STOP condition.

## Status

- **Priority**: P2
- **Effort**: M
- **Risk**: MED
- **Depends on**: reshapes R1 and R2 are steps of plans 018 and 015; R3-R5 run after 013-022
- **Category**: tech-debt
- **Planned at**: commit `bc7bbed`, 2026-12-04
- **Worker**: see each reshape

## Why this matters

This is operator step 3: for each boundary, is the data that crosses it the right shape? Most are. `Models.swift`
really is the single source, the renderer really is one pipeline, and the engine has no SwiftUI. Five places are
off. Two are already steps in other plans. Three are small reshapes below. One large idea (splitting
`EditorModel`) is judged and deferred with a reason.

## Boundary review

| Boundary | What crosses | Verdict |
|---|---|---|
| `ShottKit/Document` (`Models.swift`, `History.swift`) to everything | `ShotDocument` value, `DocumentState` (Codable part), `Redaction`, `Backdrop`, `Fill` | Right. One gap: a text box loses the area the user drew (**R2**, plan 015). `History` shares one `SourceImage` and drops no-op changes, as AGENTS.md requires. |
| `Document` to `Render` | `ShotDocument` in, `CGImage` out, `maxPixel`, optional `RenderCache` | Right. `Renderer.render` is the only path (`HomeView.swift:142`, `EditorModel.swift:439` and `:871`, `Export.swift:34`, `RecentStore.swift:72`). The output budget is one global constant that does not know the process (**R1** part a, plan 018 step 1). |
| `Render` to `Redact` | crop-local `[Redaction]` and a `CGImage` | Right, fails closed (`Redactor.apply` throws). Known wart: `Redactor.padded` derives the margin from the box height at burn time, so a quarter turn changes the margin. It only over-hides. Left alone. |
| `Recognize` to `App/Editor` | `[PixelRect]` word boxes, string ranges | Right. Vision runs once, off the main thread; rendering never runs it. |
| `Recents` to `App` | `RecentEdit` (id, dates, pixel size), `ShotDocument` on load | Right. `RecentStore` also owns `jpegData`, which `PhotoBackdropStore` borrows (**R1** part b, plan 018 step 3). |
| `Presets` (`PhotoBackdropStore`, `BackdropPresets`) to `Render` and `App` | a photo id, never pixels | Right. Missing: a way to delete (plan 018 step 4). The store is a global singleton default argument of `Renderer.render`; acceptable, tests inject their own. |
| `Import` to `App` and `ShottAction` | `CGImage` under a pixel budget | Right. |
| `Export` to `App` | `Data` (PNG) | Right, and after R1 also JPEG. |
| `Shared` (`SharedContainer`) to all | `UserDefaults`, folder URL, `isExtension` | Right. The setting keys are not here (**R3**). |
| `App/Editor` model to its views | `EditorModel` (`@Observable`), 884 lines | Works, too wide. Three views recompute "picked box or default" (**R4**). Four flags describe work in flight. See "Deferred". |
| `App/Editor` view to view | `CropHandle` corner math copied in three files | **R5**. |
| `App/Home`, `App/Settings` to `Editor` | `EditorModel.<name>Key` statics, `EditorModel.resetChoices` | Settings and Analytics reach into the editor's model for key names (**R3**). |
| `App/Analytics` to all | `Analytics.Event` static constructors with bucketed strings | Right: no free text can cross. `CrashReporter` builds its properties from MetricKit strings; acceptable. |
| `ShottAction` to `App/Editor` | `SourceImage`, `onClose` | Right. One empty wrapper (plan 019 step 5). |

## Reshapes

### R1 (W3, in plan 018): process-aware render budget, and encoders in Export

Covered by plan 018 steps 1 and 3. Nothing more to do here.

### R2 (W2, in plan 015): `Redaction.drawn`

Covered by plan 015.

### R3 (W2 after plans 015 and 016; W4 switches its callers after): setting keys live in Shared

Today `App/Editor/EditorModel.swift:122-131` declares nine key names:

```swift
static let lastBackdropKey = "lastBackdrop"
static let redactStyleKey = "redactStyle"
static let redactScopeKey = "redactScope"
static let redactTintKey = "redactTint"
static let redactStrengthKey = "redactStrength"
static let autoHideKey = "autoHidePrivateDetails"
static let copySavesKey = "copySavesToPhotos"
static let copyStaysKey = "copyKeepsEditing"
static let drawHintKey = "didShowDrawHint"
```

and `SettingsView`, `HomeView` and tests read them through `EditorModel`. Steps:

1. W3 creates `ShottKit/Shared/SettingKey.swift`: `enum SettingKey { static let lastBackdrop = "lastBackdrop" ... }` with the same nine string values (the values must not change: they are stored on devices).
2. W2 turns the nine statics in `EditorModel` into forwards (`static let lastBackdropKey = SettingKey.lastBackdrop`) in the same commit series, then replaces uses in its own files. W1 and W6 switch any use in their `App/Editor` files (`git grep -n "Key\b" -- App/Editor` shows them).
3. W4 replaces uses in `App/Home`, `App/Settings`, `App/Analytics`; W2 then deletes the forwards. `AGENTS.md` names `EditorModel.autoHideKey`, `copySavesKey`, `copyStaysKey`; W5 updates those three mentions.

**Verify**: `git grep -n "EditorModel\.[a-zA-Z]*Key" -- App ShottAction Tests AGENTS.md` prints nothing; CI green; `scripts/check-rules.sh` prints `rules ok`. STOP if any key string would change.

### R4 (W2, listed in plan 023): one "active redaction choice"

`RedactPanel.swift:83-85`, `RedactControls.swift:235-237` and `:277` each compute
`model.selectedRedaction?.style ?? model.redactStyle` and the same for scope, tint and strength. One computed value
on `EditorModel` replaces them. No behavior change.

### R5 (W6 then W1, listed in plan 023): corner math on `CropHandle`

`CropHandle.corners` and `CropHandle.point(in:)` in `App/Editor/CropGeometry.swift` replace the copies in
`SelectionOverlay.swift:205,220-227`, `Canvas.swift:364,376-383` and `SelectionGeometry.swift:45-50`.

## Deferred, with reasons

- **Split `EditorModel`.** It mixes the document, the redact defaults, Vision work, export, Recents and settings. A split is right in the long run, but plans 013, 015 and 016 edit it this round and it is the most-changed file in the repo. Reshape R3 and R4 first; then extract in this order when the file is quiet: redact defaults (a small `RedactChoices` value with load and save), then the work-in-flight state (`scan`, `placement`, `pendingSelection`, `isReshaping` as one enum). Do not split by file size alone.
- **Titles and hints on model enums** (`EditorTool.title`, `RedactScope.title` in `EditorModel.swift`): they are UI strings on UI-layer types inside `App/`. Correct layer. Leave.
- **`RedactScope` outside `Models.swift`**: it is the UI's two-way switch; the stored shape is `RedactTarget`. Correct. Leave.
- **A `schemaVersion` in `document.json`**: the owner's rule is no backward-compatibility work at this stage. Not planned.

## Done criteria

- [ ] R1 and R2 landed with plans 018 and 015
- [ ] R3: the grep above prints nothing and CI is green
- [ ] R4 and R5 landed with plan 023
- [ ] No user-visible change in the `ui-screenshots` artifact

## STOP conditions

- The code at the locations in "Current state" does not match the excerpts.
- A verification fails twice after a reasonable fix attempt.
- The fix needs a file outside the in-scope list (another worker owns it). Report the exact change you need.
- R3 would change a stored key string or lose a setting on update.

## Maintenance notes

- New settings go in `SettingKey` and are read from `SharedContainer.defaults`; add each to `EditorModel.resetChoices` when it is an editor choice.
