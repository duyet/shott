# Plan 037: Docs and the site describe the editor that shipped

> **Executor instructions**: Follow this plan step by step. Work only in `/home/duyet/project/shott-037`. Do not edit `/home/duyet/project/shott`. Do not push or merge. Words only. Do not change Swift, colors, or the icon.
>
> **Drift check**: `git diff --stat 92d7714..HEAD -- README.md AGENTS.md docs/testflight.md docs/design/one-thumb.md docs/design/arrows.md docs/design/text.md site/src/pages/home.tsx site/src/pages/support.tsx`

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: docs
- **Planned at**: commit `92d7714`, 2026-12-20

## Why this matters

The public site, the README, and two design docs still describe controls that are gone. An agent that trusts them will put Copy back in coral, or put a tool back in a sheet.

## What is true (do not invent a different UI)

- Copy is the top-bar ink capsule (`Theme.ink`, words in `Theme.page`). On a phone on its side it is the top of the trailing column. The chevron on that capsule holds Share and Save to Photos. It is not coral. Home's Paste capsule is the coral one.
- Paste sits at the bottom of Home, under Photos and Files, only while the clipboard has an image Shott did not just copy.
- Add is the seventh dock tool, not "More and the +".
- Recent in the editor is the `ready.recent` chip in the tray, not "More then Recent".
- Text adds a note and starts typing. Copying words is a hold, then Copy words. A QR code is read only when the hold is on words next to it, or before the screenshot's words have been read (`docs/design/one-thumb.md` around line 183). Do not promise a QR code with no words beside it.
- Nothing in the editor opens as a sheet. Tool options are dock trays. `docs/design/draw.md` already has a "Now" banner; arrows and text do not.
- The TestFlight archive is unsigned (`CODE_SIGNING_ALLOWED=NO`) and `.github/scripts/ci-signing.mjs` signs it. `testflight.yml` caches `SourcePackages`. `docs/testflight.md` line 3 is already correct. Line 19 is not.

## Out of scope

- Do not change paid vs free. The site says free. `AGENTS.md` and `docs/app-store.md` say a one-time paid download. Leave that contradiction.
- Do not add a barcode scan, multi-image Recents in the share extension, or an arrow that sticks to two screenshots.
- Do not restyle a button. Do not touch `design/icon`, `Mark`, or favicons.
- Do not rewrite render, geometry, or undo sections of `arrows.md` and `text.md`.

## Steps

### Step 1: README and AGENTS.md

- `README.md` around line 30: Paste is not a wide card at the top. It is under Photos and Files.
- `README.md` around line 35: Text is not "Drag over text or a QR code". Say the note, and the hold → Copy words, including a QR code only beside words.
- `AGENTS.md` around line 35: "one coral export capsule" → the ink capsule already specified around line 33. Leave Paste coral.

### Step 2: one-thumb.md and testflight.md

- `docs/design/one-thumb.md` around line 196: same ink capsule, not coral.
- `docs/testflight.md` line 19: replace the automatic-signing and "no cache" sentence so it matches line 3 and the `SourcePackages` cache. Do not contradict line 3.

### Step 3: arrows.md and text.md

Add the same kind of banner `docs/design/draw.md` has: where the control section disagrees with `docs/design/one-thumb.md` section 8, that file wins. Replace the floating `ArrowBar` / `NoteBar` and the sheet paragraphs with the dock tray (`App/Editor/Panels/ArrowPanel.swift` is a `ToolTray` with More and Add an arrow; text is the same kind of tray). Leave styles, geometry, and undo alone.

### Step 4: Site

`site/src/pages/support.tsx`:

- `several`: Add is the dock tool, not "More and the +".
- `text`: QR only beside words (or before words are read), not every code.
- `export`: Copy is the top-bar ink capsule; Share and Save are in its chevron. Not the bottom right, and not "More beside it".

`site/src/pages/home.tsx`:

- "Copy text" card: same QR limit.
- "Copy in one tap": Copy is the top bar, not the bottom corner. The alt text must not say "coral Copy button".
- "recent edits": the Recent chip, not "More then Recent".
- "Several on one backdrop" has no `shots`. Add `{ name: "multi", alt: "..." }`. `site/src/screens.json` already lists `multi` at 640×1281. Match the `shots` shape the other cards use.

### Step 5: Check

Search the edited files for "coral export", "bottom right", "bottom corner", "More then Recent", "More and the +", and "Drag over text". Each hit is either gone or still true (Paste may still say bottom). Do not run the site build unless a TypeScript error is obvious from the edit. No Swift.

## Done criteria

- [ ] The phrases above are gone from the files you edited
- [ ] Paid vs free text is unchanged
- [ ] Arrow and text render/geometry sections are unchanged
- [ ] One commit on `plan/037-docs-truth`

## STOP conditions

- A sentence you are about to change is the only place a still-true rule lives (for example redaction burn-in, or "the extension edits one screenshot"). Leave that sentence and report it.

## Worktree

`/home/duyet/project/shott-037`, branch `plan/037-docs-truth`, from `92d7714`.
