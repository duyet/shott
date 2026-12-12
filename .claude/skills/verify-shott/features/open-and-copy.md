# Open and copy

The core loop: open a screenshot from Home, then Copy puts the finished PNG on the clipboard, keeps the edit in Recent
and goes back to Home, in five taps or fewer.

## Sub-features

- `open.photos`: Photos opens the system picker (no Photos permission).
- `open.paste`: the Paste card shows only while the clipboard holds an image Shott did not copy itself.
- `open.files`: Files opens the document picker.
- `open.recent`: a Recent tile reopens an edit exactly as it was left.
- `copy.back`: Copy copies, shows a toast, keeps the edit in Recent and returns Home.

## How to get to it (user POV)

- Launch: Home shows Photos and Files side by side, Paste above them when there is an image to paste, Recent below.
- Editor: Copy (soft peach) in the action row; Home's Paste is the system paste control, coral; Back returns Home and keeps the edit.

## Driving it with XCUITest on CI

Preconditions: `-fixture -uitest` opens the sample screenshot straight in the editor; `-uitest` alone starts on Home.
- Open: launch with `["-uitest"]`, assert `home.photos` and `home.openFile` exist. Result: Home is showing.
- Copy: launch with `["-fixture", "-uitest"]`, tap `export.copy`. Result: a toast, then Home with `recent.0`.
- Reopen: tap `recent.0`. Result: the editor opens with the same marks (`editor.undo` state and tool values match).
- Classes: `HomeTests`, `EditorFlowTests`. Run: `verify.sh launch <branch> ShottUITests/HomeTests`.

## Gotchas

- Paste needs clipboard pixels; iOS asks before an app reads them, so the Paste card is line art and the simulator's
  paste prompt can block a test. Prefer `-fixture` to Paste for anything but the Paste card itself.
- Settings can make Copy also save to Photos or stay in the editor; `-uitest` resets both to off.
