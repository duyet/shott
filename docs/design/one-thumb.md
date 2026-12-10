# One-thumb flow: the dock, the tray and taps on the picture

Status: built on `feat/redesign-one-thumb`. It replaces the top bar, the tool sheets, the side columns and the
floating bars of `editor-redesign.md`. Sections 1.1 (tools and order), 1.2 (symbols and names) and 2 (states) of that
file still hold. Where this file and `AGENTS.md` disagree, `AGENTS.md` wins.

## 1. The idea

Everything is reached with the thumb of the hand that holds the phone, and the picture never jumps.

- The picture has the room. At rest only one row sits under it.
- Nothing opens as a sheet, in any layout, and nothing floats next to a mark.
- Copy is always in the same place, one tap away: the bottom right corner. Home's Paste is in that corner too.

## 2. The action row

Always on screen, under the picture: Back, Undo and Redo, More, Copy.

| Control | Identifier | Notes |
|---|---|---|
| Back | `editor.done` | Keeps the edit in Recent and goes Home. |
| Undo, Redo | `editor.undo`, `editor.redo` | One capsule. A two-finger tap on the picture undoes too. |
| More | `editor.more` | Swaps the tray for Share, Save, Add a screenshot and Recent. |
| Copy | `export.copy` | The one coral control (`AccentColor`, words in `Theme.onAccent`), 56 points tall. |

On a phone on its side the row is a column at the trailing edge, with a round Copy at the bottom. On iPad it is
440 points wide and centered. The row rides above the keyboard, so Copy stays in reach while a note is typed.

The output size is a small label at the top of the picture.

## 3. The dock

The dock is one solid card over the lower part of the picture: a tray above the six tools.

- At rest it is folded away. A tap on bare picture, or on the page around it, brings it up. The next such tap folds
  it. Opening a tool, picking a box, a line, an arrow or a note, and the action row's More bring it up too
  (`EditorModel.dockIsShown`).
- The canvas keeps its frame. The dock is an overlay, so nothing under it is laid out again. `EditorView` measures
  how much of the canvas it covers and gives that to `EditorCanvas.cover`.
- When what is picked would sit under the dock, the picture moves up just far enough (a transform, at most the
  dock's height). Two fingers can pan the covered part of the picture into view at any time. Crop is the one tool
  that fits the picture above the dock, since all four corners must be in reach.
- On a phone on its side the tools run down the trailing edge and the tray is a card beside them
  (`LayoutStyle.trayWidth`). On iPad the dock is the same card, 440 points wide.

### The tray

The tray is two 44 point rows (`TrayMetrics`, `ToolTray`) and never changes height while tools change. Its rows
scroll inside it. At the accessibility text sizes it is up to 1.3 times taller, shows about one row and scrolls to
the rest.

| The tray shows | When |
|---|---|
| `ReadyTray` | No tool open and nothing picked. |
| The tool's options | A tool is open, or a mark of that tool is picked (`EditorModel.trayTool`). |
| `MoreTray`, `RecentTray` | The action row's More, then Recent. |

- There is no Done. A tap on the tool the tray shows puts it away and lets go of what is picked
  (`EditorModel.toggleInDock`). A tap on another tool swaps the tray.
- Each tool keeps the two rows used most in view and the rest behind a round More at the tray's edge. Delete or Add
  sits under More.
- The fuller set of colors (More colors, or a hold on a color) takes the whole tray.
- Every row is 44 points tall, so two fit: a segmented row draws its ink capsule 38 points tall inside it
  (`PastelSegmented(isCompact:)`), and a backdrop swatch is 38 points with a 3 point ring.
- The rows' scroll view reaches the tray's leading edge, so a swipe that starts on that edge scrolls the rows even
  where sliders fill them. The UI tests scroll there (`revealInTray`).
- Hide's Text or Area switch always shows both names in full. It takes the width the names need and the four styles
  share the rest (the symbols show beside the names on iPad only). At the accessibility text sizes the switch takes a
  row of its own, the styles the next, and the tray scrolls to the colors.
- `ReadyTray`: a chip with how many details are hidden (a tap opens Hide), one line about the gestures, then None,
  the gradients and All backdrops, each one tap and one undo step (`chooseBackdropGradient`). With two or more
  screenshots the second row is `ImageStrip`.

| Tool | Two rows | Behind More | Edge |
|---|---|---|---|
| Backdrop | Solid, Colormix or Image; the swatches | gradient style, image blur, the sliders, layout, Recenter, aspect | More, Remove |
| Draw | Pen, Marker, Eraser; colors | width | More, Delete |
| Arrow | four styles; colors | edge colors, width | More, Delete or Add |
| Text | four looks and Edit; colors | fonts, alignment, size | More, keyboard down or Delete or Add |
| Hide | Text or Area and four styles; colors (pixelate: strength) | blur strength, Find private, Add a box | More, Delete |
| Crop | aspects; a hint | | Turn, Reset |

## 4. Taps on the picture

One finger, with no tool open or in Hide (`EditorModel.tapPicture(at:)`):

1. On a box: picks it.
2. On a word the look found that is not hidden yet: hides it at once as a text box over that word. It is one undo
   step, answers with a light haptic, and the box is picked, so the tray shows its options.
3. With something picked: lets go of it.
4. On bare picture with no tool open: shows the dock, or folds it away.

A drag still draws a box and a hold still copies the words under the finger.

The words come from the Vision pass every new screenshot already gets when it opens (`TextFinder.scan` returns the
private details and every word box). A reopened Recent, and a new screenshot with auto-hide off, get one words-only
pass (`EditorModel.readWords`), which hides nothing. The share extension skips it when memory is low. Words are
kept per screenshot with the size and turn they were read at, so a later turn maps them (`tappableWords`).

**No chips.** The first design listed found words as chips in the tray. A tap on the word itself is quicker and
needs no reading, so the chips are gone. What auto-hide already hid shows as the count in `ReadyTray`.

Two gestures begin with a tap that must not count:

- A double tap zooms. Its two taps toggle the dock twice, which leaves it as it was, and a word its first tap hid is
  shown again (`takeBackWordTap`).
- A two-finger tap undoes one step (`undoByTwoFingerTap`). The tap its first finger made is taken back, and taps are
  ignored for a moment after it.

## 5. Text

Opening Text adds the placeholder note and starts typing in it at once: the keyboard is up and the placeholder is
selected. While the words are typed the six tools step aside, the tray and the action row sit above the keyboard,
and the tray's edge has the button that puts the keyboard away.

## 6. Tests

- `Tests/ShottKitTests/OneThumbTests.swift`: a tap on a word is one box and one undo step, hidden words are not
  offered again, the dock toggles, the two-finger tap and the double tap take their first tap back.
- `UITests/OneThumbTests.swift`: the captures `OneThumb-rest`, `OneThumb-ready`, `OneThumb-word-tapped`,
  `OneThumb-hide`, `OneThumb-arrow`, `OneThumb-text-typing`, `OneThumb-backdrop` and `OneThumb-home`, and the
  check that the picture's frame is the same with the dock folded, up, and with a tool open.
- UI tests launch with the dock up (`-uitest`), so they reach the tools. `-dockAtRest` keeps it folded as it is for
  everyone else.

## 7. Known limits

- While a tool is open the lower part of the picture is under the dock. Two fingers pan it into view.
- In Draw the first finger of a two-finger tap can leave a dot, which the undo then takes away.
