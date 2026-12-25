# Plan 045: The docs describe the editor that shipped

> **Executor instructions**: Follow this plan step by step. Docs only. Do not update `plans/README.md`.
>
> **Drift check**: `git diff --stat bc7cf31..HEAD -- docs/design/one-thumb.md docs/design/text.md docs/design/interaction-v3.md docs/testflight.md AGENTS.md README.md`
> On a mismatch with a sentence this plan quotes, STOP.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: docs
- **Planned at**: commit `bc7cf31`, 2026-12-25

## Why this matters

Several docs still describe an editor that has since changed. An agent that trusts the stale sentence will undo the hold menu, put Copy back on the tool bar, or shorten the TestFlight gate. The code is already right. This plan only corrects the sentences.

## Current state

Quote each stale sentence and the code that contradicts it. Change only the stale sentence. Do not rewrite the surrounding sections.

1. `docs/design/one-thumb.md` section 7, the third bullet: "The hold menu opens with no tool open and in Hide. In Draw, Arrow and Text a still finger belongs to the tool." Section 4.1 already says the hold works with no tool and with Backdrop, Draw, Arrow, Text, or Hide, and that Crop keeps the finger. `App/Editor/Canvas.swift` `holdsDuringTool` is true for `.backdrop, .draw, .arrow, .text` only.

2. `docs/design/text.md` "Where it lives": "Text is the third tool on the bar, after Arrow and before Hide: Backdrop, Arrow, Text, Hide, Crop, then the wand and Copy." The dock order in `EditorModel` is backdrop, draw, arrow, text, redact, crop, then Add. Copy is the top-bar ink capsule (`EditorView`), not a `ViewThatFits` on the tool bar.

3. `docs/design/interaction-v3.md` section 7: "the coral Copy" and "the 440 pt card on iPad." Section 9 of the same file already says the capsule is ink. `LayoutChrome.fitting` uses `rail` when the window is wider than it is tall and at least 480 points wide, including an iPad on its side. `wide` (the 440-point dock) is a tall window at least 700 points wide. Copy's capsule is `Theme.ink`.

4. `AGENTS.md` UI rules, the editor bullet: "when the window is wider than it is tall (a phone or iPad on its side, a resized pane) it floats in the corner". `LayoutStyle.railMinWidth` is 480. A 300×200 window stays stacked. `docs/design/one-thumb.md` section 9 already has the 480-point floor. `AGENTS.md` wins when they disagree, so this sentence must gain the floor.

5. `docs/testflight.md`: "The `gate` job also waits (up to 60 minutes)". `.github/workflows/testflight.yml` uses `deadline=$((SECONDS + 6000))` and the error text says "after 100 minutes".

6. `README.md`: "CI builds and tests every push to `main`." `.github/workflows/ci.yml` ignores `**/*.md`, `docs/**`, `site/**`, `design/**`, `.claude/**`, `.herdr-desk.json`, and `LICENSE`. The README also says to run `actionlint` before pushing. CI runs `docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color`.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Stale hold sentence is gone | `grep -n "still finger belongs to the tool" docs/design/one-thumb.md` | no output, exit 1 |
| Gate wait | `grep -n "100 minutes" docs/testflight.md` | one match |
| Rail floor | `grep -n "480" AGENTS.md` | a match in the editor bullet |

`grep` exiting 1 on no match is success for the first command.

## Scope

**In scope**: the six files listed in the drift check.

**Out of scope**: any Swift, any workflow YAML, `docs/design/one-thumb.md` section 4.1 (it is already correct), screenshots, the site.

## Git workflow

- Branch: `advisor/045-docs-truth`
- One commit: `docs: describe the hold, the dock, and the gate that shipped`
- Do not push.

## Steps

### Step 1: Replace the six stale sentences

- Section 7 of `one-thumb.md`: the hold opens with no tool and with Backdrop, Draw, Arrow, Text, or Hide. Crop keeps the finger for its handles. Point at section 4.1 rather than restating the whole menu.
- `text.md`: Text is the fourth tool, after Draw and Arrow. The dock is Backdrop, Draw, Arrow, Text, Hide, Crop, then Add. Copy is the ink capsule in the top bar.
- `interaction-v3.md` section 7: Copy is the ink capsule. iPad chrome comes from `LayoutChrome.fitting`: rail when the window is wider than it is tall and at least 480 points wide, wide only when the window is tall and at least 700 points wide.
- `AGENTS.md`: add "and at least 480 points wide" to the sentence that says the dock floats when the window is wider than it is tall.
- `docs/testflight.md`: 60 minutes → 100 minutes. Do not change the rest of the shipping paragraph.
- `README.md`: say that a push which only touches the ignored paths does not start CI, that a branch run is `gh workflow run ci.yml --ref <branch>`, and that the actionlint check is `docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.12 -color`.

**Verify**: the three grep commands in the table, with the results listed there.

## Done criteria

- [ ] The three greps match the table
- [ ] `grep -n "coral Copy" docs/design/interaction-v3.md` finds nothing in section 7
- [ ] `grep -n "third tool" docs/design/text.md` finds nothing
- [ ] No file outside the six is modified

## STOP conditions

- A quoted sentence is already gone (someone else fixed it). Skip that sentence and say so. Do not invent a new one.
- A fix seems to require a code change. STOP.

## Maintenance notes

Section 4.1 of `one-thumb.md` is the hold rule. Section 7 must not grow a second version of it.
