# Plan 026: TestFlight feedback audit

Audit of every ask in the TestFlight feedback issues #17, #18, #20, #27, #36, #37 and #38, on 2026-12-09, against
`origin/main` at `939dfeb` and the open branches `fix/37-colors-arrow-edge` (`46c3f73`) and `fix/38-inset-default`
(no commit yet when this was written). One issue often holds several asks, and a closed issue may have had only its
first one fixed, so each ask has its own row. Tester text was read as data only. The tester's screenshots are in App
Store Connect and were not seen; layout rows were checked against the captures in `docs/launch/readme` (CI run
48267278822).

Every ask below is now in main (2026-12-11): #17 strength tap `26949d0`, Erase's clear "None" dot `536413c`,
#37 `92c50b5`, #38 `e3570d5`. The rows keep the status they had when the audit was written.

Status: **done** (in main), **branch** (on another agent's branch, not redone here), **built** (on
`fix/feedback-audit`), **partly**, **missing**.

| Issue | Ask | Status | Evidence |
|-------|-----|--------|----------|
| #17 | Tap the blur button again to switch the level of blur | built | It was turned down when the issue was closed ("the slider is a second control"). The owner had not made that call. Built here: `EditorModel.chooseRedactStyle` steps the strength when the style is already the picked one (`EditorModel.nextStrength`), test `aTapOnThePickedBlurStepsItsStrength`. See "Product calls". |
| #17 | A way to change the blur strength at all | done | `2df1918`, `4335a81`; the slider is inline on the bar: `App/Editor/RedactControls.swift:261` (`RedactStrengthSlider`), `UITests/RedactFlowTests.swift:127`. |
| #17 | A clear color that matches the background | done | Erase fills the box from the pixels around it, and Gray adds no wash: `ShottKit/Redact/Redactor.swift:112-114`, `ShottKit/Redact/Erase.swift:7`. See "Product calls" for the name of that dot. |
| #18 | The black background is not good | done | `8fefc5e`: the dark page is a warm cocoa, `App/Design/Theme.swift:8`. The old dark checkerboard editor is gone (`a1d610a`). |
| #18 | The picture overflows at the top | done | The canvas sits under the top bar in a safe-area inset (`App/Editor/EditorView.swift`, `arranged`), keeps a 24 pt margin (`App/Editor/Canvas.swift:47`) and clips a zoomed picture (`Canvas.swift:119`). Notices sit under the measured top bar (plan 025 A10). |
| #18 | The bottom side is not equal | done | In `docs/launch/readme/editor.png` the gap from the top bar to the picture and from the picture to the tool bar are both about 20 pt; the size label sits inside the lower one. Not checked against the tester's own screenshot. |
| #20 | Cannot drag to draw a box while zoomed in | done | `4eb16e5`, `085b4d0`: `App/Editor/SelectionOverlay.swift:11-14`, capture "Box drawn while zoomed" (`UITests/RedactFlowTests.swift:206`). |
| #20 | Move the floating toolbar | done | `085b4d0`: the bar of a picked box, arrow, line and note all go through `floatingBar` with a drag handle (`App/Editor/Canvas.swift:375-417`); `testTheBarMovesOutOfTheWay` (`UITests/RedactFlowTests.swift:267`). The tool bar at the bottom does not move; see "Product calls". |
| #27 | Highlight a tool that is already used | done | `c847ce2`, then the ink dot of `a1d610a`: `EditorModel.isInUse` (`App/Editor/EditorModel.swift:472`) covers all six tools, drawn in `App/Editor/Toolbar.swift:123`. With several screenshots the dots are for the active one, as the tools are. |
| #36 | Text can sit over the backdrop | done | `59626cf`: marks live in the screenshot's pixel frame and are drawn over the cards (`docs/design/canvas-marks.md`, `EditorModel.onCanvas` at `App/Editor/EditorModel.swift:1795`). |
| #37 | A color picker with more colors | branch | `fix/37-colors-arrow-edge` `46c3f73`: every row of color dots ends with a More colors dot that opens `RedactPalette`. In main today the fuller set is only behind a hold on a dot. |
| #37 | A custom arrow border color | branch | `fix/37-colors-arrow-edge` `46c3f73`: `Arrow.edge`, an Edge row in `ArrowStyleOptions`. |
| #38 | Inset is 0 by default | branch | Owned by `fix/38-inset-default`, which had no commit yet. `Backdrop.init` already defaults `inset` to 0 (`ShottKit/Document/Models.swift:87`), so the report is most likely about the remembered backdrop (`rememberBackdrop`), which that branch owns. Not touched here. |

## Built on `fix/feedback-audit`

### #17: a tap on the picked style steps its strength

- A tap on Blur or Pixelate while it is already the picked style steps the strength through the slider's two ends
  and its middle: soft (0), middle (0.5), strong (1), then soft again. From the default (strong) the first tap gives
  the softest blur, so the change is easy to see.
- It is one undo step per tap, it is remembered for new boxes like a slider drag, and it works the same on the
  box's bar and in the Hide panel (both use `RedactStyleRow`). Redact and Erase have no strength, so a second tap
  on them does nothing, as before.
- The slider stays. It shows the level the tap chose, so the two controls never disagree. VoiceOver reads "Tap
  again to change the strength" on the picked style.
- No new control and no extra tap in the core loop.
- Files: `App/Editor/EditorModel.swift` (`chooseRedactStyle`, `strengthSteps`, `nextStrength`),
  `App/Editor/RedactControls.swift` (one hint line in `RedactStyleRow`, no color row touched), `AGENTS.md`,
  `Tests/ShottKitTests/EditorModelTests.swift`.
- Known side effect: `testDoubleTapOnTheBarDoesNotZoom` double taps Blur, so its box now ends at the middle
  strength. The test only checks the zoom and the pick.

## Product calls for the owner

| Issue | Question | Recommendation | Built? |
|-------|----------|----------------|--------|
| #17 | Should a second tap on Blur change its level when a slider already does? | Yes. The tester asked for it in so many words, it costs no space, and one tap is quicker than a slider drag in the core loop. To take it back, delete the `if style == active.style` branch in `chooseRedactStyle`. | Yes (low risk, reversible) |
| #17 | With Erase, the Gray dot means "no tint, match the ground". Should it read as a clear dot (a slashed circle named "None")? | Yes, for Erase only. It would say what the tester asked for ("clear color"). It is a change to the color rows, which `fix/37-colors-arrow-edge` owns, so do it after that branch lands. | No |
| #20 | Should the bottom tool bar be movable too? | No. The report came from v0.1.1x, where the only floating bar was the box's bar, and that one moves now. A tool bar that moves would break the fixed layouts of `LayoutStyle` (stacked, rail, wide) for no gain in the core loop. | No |
| #27 | With several screenshots, should a dot show when any screenshot uses the tool? | No. The tools act on the active screenshot, and the dot says what a tap on the tool will show. | No |

## Not done, and why

- Nothing was changed for #18, #20, #27 and #36: every ask is in main.
- #37 and #38 belong to their branches. The `AGENTS.md` line on redactions is edited both here and on
  `fix/37-colors-arrow-edge`, so whichever lands second needs a small hand merge of that one line.
- There is no Mac here. The Swift change was checked by reading its callers; CI on the branch compiles and tests it.
