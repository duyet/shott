# Interaction v3: one Tools button, a dock that makes room

Status: accepted 2026-12-15, on the recommended option of every question. Follows interaction v2 (`one-thumb.md`,
section 8). Where this file and `AGENTS.md` disagree, `AGENTS.md` wins.

## 1. What is wrong today

- The action row has two controls for one card: Tools folds the dock and the three dots open a tray with Recent
  and a gesture hint.
- The dock is an overlay. With a tool open, the lower part of the screenshot sits behind it, and two fingers have
  to pan it into view.
- At rest the dock is three rows tall: a hint, the backdrops, then the tools.

## 2. The action row

Undo and Redo stay on the left in one capsule. The row ends with one control at the trailing edge: Tools.

| Control | Identifier | Behavior |
|---|---|---|
| Undo, Redo | `editor.undo`, `editor.redo` | Unchanged. |
| Tools | `dock.expand` / `dock.fold` | Toggles the dock. The chevron points up when folded and down when open. Off in Crop and while a note is typed. |
| Recent | `ready.recent` | A chip in the tray at rest, when another edit exists. Swaps the tray for Recent. |
| More | `editor.more` | Retired. Its tray and hint move into the dock. |

## 3. The picture makes room

The dock becomes a bottom inset instead of an overlay. When it slides up, the canvas gets shorter and the picture
re-fits above it.

- The re-fit runs with the dock's slide, 0.25 s, so the picture settles as the card arrives.
- While a finger is down the picture keeps the area it started in, so a tray that opens mid-drag cannot move it
  out from under the finger; it settles when the finger lifts.
- Crop already fits the picture above the dock. This makes that the rule in every tool.
- On a phone on its side, the dock stays an overlay in the bottom corner: the height is short, so the picture keeps its size and lifts what is picked into view (`EditorCanvas.cover`).
- While a note is typed, the dock keeps only its tray, so the keyboard does not squeeze the picture twice.
- Two-finger pan stays, for a zoomed picture.

Rule change (accepted): `AGENTS.md` and `one-thumb.md` section 3 used to say the canvas never changes its frame
when the dock comes up. Both now say the dock takes its room from the canvas.

## 4. Recent and the hint

The More tray is retired. At rest, the tray's first row carries a Recent chip beside the hidden count; a tap
swaps the tray for the recent edits. The gesture hint becomes a first-run coach shown once, not a permanent row.

## 5. A shorter dock

1. At rest the tray is one row: the hidden chip, the Recent chip, the backdrop swatches and All. With several
   screenshots the swatches give way to their strip on a second row, as before.
2. The in-use dot becomes a 5 pt badge on the symbol's corner instead of a reserved slot under every name. Tool
   cells drop from 51 to 44 pt.
3. The hairline between tray and tools becomes 8 pt of space.
4. Names still appear from 324 pt of dock width; below that, symbols alone.
5. A tool open still shows two rows of options.

## 6. States and motion

| State | How to enter | What happens |
|---|---|---|
| At rest | Open, or Tools while up | Dock folded. The picture has the full height. |
| Dock up | Tools, or a tap on the picture | The dock slides up and the picture re-fits above it. |
| Tool open | A tap on a tool | The tray swaps to the tool. The dock grows and the picture re-fits again. |
| Recent | The Recent chip | The tray swaps to the recent edits. Tapping the chip again returns. |
| Typing | Text, or a tap on a note | The dock keeps the tray only. The action row rides above the keyboard. |
| Crop | Crop | Tools is off. Cancel and Done take the top bar. |

| Motion | Detail |
|---|---|
| Dock up or down | Slide with a fade, snappy, 0.25 s. The chevron turns over. |
| Picture re-fit | Same duration as the slide. |
| Tray swap | Cross-fade, 0.2 s. |
| Reduce Motion | Fade only. The picture re-fits without animation. |

## 7. Unchanged

The top bar (Back, the export group, Copy as the ink capsule), the hold menu, the double tap and the two-finger tap,
each tool's tray contents and its More and Delete edge buttons, zoom, the output size label, and the rail column on
a phone on its side. iPad chrome comes from `LayoutChrome.fitting`: rail when the window is wider than it is tall
and at least 480 points wide, wide only when the window is tall and at least 700 points wide.

## 8. Decisions

| Question | Chosen |
|---|---|
| Tools button | Label + chevron |
| Recent | Chip in the tray |
| Dock at rest | One tray row + tools |
| Picture | Always re-fit |
| While typing | Tray only |

## 9. Export capsule and drag

- The top right is one ink capsule: Copy, and a chevron holding Share and Save to Photos (`export.menu`). The
  export group and Copy used to be two controls; test feedback on build 36 asked for the three icons to be merged.
- At rest on a picture with a backdrop, a one-finger drag on one screenshot of several moves that screenshot
  inside the canvas the drag started on. When the finger lifts, the frame grows so the padding on the left
  matches the right, and the top matches the bottom
  (`Layout.equalPadding`, issue #57). A drag on the only screenshot, or on the backdrop, does not shove the
  picture off center, unless a screenshot was resized. A drag that starts on a mark keeps its mark meaning, and
  drawing a hide area is Hide's. A short drag is a tap and does what a tap does. Zoomed in, a drag keeps its old
  meaning. With no backdrop there is nothing to move, so a drag still draws a box. Reopening an edit centers it
  again unless a screenshot was resized.
