# Buttons

Status: built on `feat/button-system`. The code is `App/Design/Buttons.swift`. A call site gives a label and picks a
style. The style gives the font, the ink, the ground, the size, and the pressed and disabled states, so no button
sets these itself. Where this file and `AGENTS.md` disagree, `AGENTS.md` wins.

## 1. The set

| Style | Looks like | Use it for |
|---|---|---|
| `IconButtonStyle` | A 44 point circle with one symbol. | One action that a symbol says alone: Back, Undo, More, Delete, Add, Settings. |
| `CapsuleButtonStyle` | A capsule 44 points tall with a word, or a symbol and a word. | An action that needs a word: Done, Share, Save, Recenter, a chip. |
| `ToolButtonStyle` with `ToolLabel` | A symbol over its name. | The tools on the dock and the items of the hold menu. |
| `ChoiceButtonStyle` | A cell at least 44 points each way, the picked one on ink. | One of a row of choices: a style, a font, an arrangement. |
| `PressScaleButtonStyle` | The picture itself. | A picture that is tapped: a tile, a swatch, a thumbnail, a color dot, a segment. |

### Icon button

- `ground: .soft` (the default) is for a button on a card or in the tray. `.card` is for one on the page or over the
  picture: a solid card with the shadow of `floatingCard`. `.clear` is for buttons that share one card, as Undo and
  Redo do.
- `isOn` fills it ink with the symbol in `Theme.page`, as More is while its rows show.
- `isDestructive` draws the symbol in `Theme.danger`. Delete and Remove are the only ones.
- `TrayActionButton`, `TrayMoreButton` and `BarDeleteButton` are this style with a label and an identifier.

### Capsule

- `kind: .soft` (the default) is every ordinary action on a card. `.card` is one on the page or over the picture
  (Tools, Cancel, the zoom chip): a solid card with the shadow of `floatingCard`. `.ink` is the one main action of a
  card, a sheet or a mode (Done, Share on the consent card). `.accent` is Copy alone, the primary action: the soft
  peach `Theme.accentSoft` (the coral softened to a pastel, `#F6AE96`, `#EFA188` in dark), words in
  `Theme.onAccent`, the dark ink in both appearances, and a neutral shadow (`Theme.accentShadow`), not a coral glow.
  The coral `Theme.accent` is kept for thin marks: the Copied check, a selection ring, a switch. Home's Paste is the
  system `PasteButton`, kept coral (`Theme.accent`): iOS draws its label white, and only that control reads the
  clipboard without asking.
- `isOn` fills a soft capsule ink, for a chip that is picked (an aspect, Same size).
- `width`: `.hug` (the default), `.fill` for the whole row, `.round` for a symbol alone (Copy on a phone on its side).
- `PanelPillButton` and `PanelDoneButton` are this style with a title.

### Tool

The open tool sits on an ink ground with rounded corners. A pressed one sits on `pressed`: the tool's own pastel on
the dock, the soft ground in the hold menu. The dock adds the in-use dot under the label.

### Choice

The picked cell sits on ink with `Theme.Radius.swatch` corners. `isFilled` gives the others the soft ground, for a
choice that stands alone (Auto edge) or a row with gaps (the layout styles). A row of drawings (arrow styles, hide
styles, text looks) passes the ink to its drawing itself.

## 2. One scale

| What | Value |
|---|---|
| Hit area | 44 points (`Theme.target`) at least, every button. |
| Action symbols | `Theme.Symbol.action`: body, semibold. It follows Dynamic Type up to xxxLarge, where it still fits its circle. |
| Tool symbols | `Theme.Symbol.tool`: 20 points, medium. `toolLarge` (26, semibold) at the accessibility sizes, where the names hide. |
| Capsule words | Subheadline, semibold. Copy: `Theme.title(.headline)`. |
| Side padding of a capsule | 14 points. |
| Pressed | A shrink to 0.96 (`pressFeedback`), and the soft ground one step darker (`Theme.pressedFill`). |
| Disabled | `Theme.disabledOpacity` (0.4). Copy does not dim: it shows progress. |
| A group | Buttons that belong together share one card: `.clear` icon buttons in a `floatingCard` capsule (Undo and Redo, Share and Save). |
| Colors | Ink on `Theme.softFill` or `Theme.surface`; `Theme.page` on ink; `Theme.onAccent` on the peach (`Theme.accentSoft`). |

## 3. Symbols

- SF Symbols only, in the outline variant, drawn monochrome. A fill variant is for a status mark in a notice
  (`checkmark.circle.fill`, `exclamationmark.triangle.fill`), never for a button.
- One symbol for one meaning: `rotate.right` turns (the picture, a gradient), `arrow.counterclockwise` resets,
  `ellipsis` is more, `plus` adds, `trash` deletes, `doc.on.doc` copies, `chevron.up` and `chevron.down` show
  and fold the dock.
- A button with a symbol alone has an accessibility label.
- `SymbolTests` checks that every name exists. Add a new one there.

## 4. What is not in the set

- Settings rows and context menus are the system's list rows and menus, tinted ink.
- Home's Paste is the system `PasteButton`, coral, with iOS's white label; a custom `UIPasteControl` did not open the
  editor on paste.
- Sliders, switches and `PastelSegmented` are controls, not buttons. A segment takes `PressScaleButtonStyle`.
- No Liquid Glass, no `.bordered`, no `.plain`, and no system toolbar buttons.
