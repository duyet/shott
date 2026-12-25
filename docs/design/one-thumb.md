# One-thumb flow: the dock, the tray, taps and holds on the picture

Status: built on `feat/redesign-one-thumb`. It replaces the top bar, the tool sheets, the side columns and the
floating bars of `editor-redesign.md`. Sections 1.1 (tools and order), 1.2 (symbols and names) and 2 (states) of that
file still hold. Where this file and `AGENTS.md` disagree, `AGENTS.md` wins.

**Section 8, "Interaction v2", is the newest design.** Where it and sections 1 to 5 disagree (where Copy is, the
action row, the Backdrop tray, Done in Crop), section 8 wins.

## 1. The idea

Everything is reached with the thumb of the hand that holds the phone, and the picture never jumps.

- The picture has the room. At rest only one row sits under it.
- Nothing opens as a sheet, in any layout, and nothing floats next to a mark.
- Copy is the top-bar ink capsule, one tap away. On a phone on its side it is the top of the trailing column. Home's Paste capsule is coral and sits in the bottom right corner.

## 2. The action row

Always on screen, under the picture: Back, Undo and Redo, More, Copy.

| Control | Identifier | Notes |
|---|---|---|
| Back | `editor.done` | Keeps the edit in Recent and goes Home. |
| Undo, Redo | `editor.undo`, `editor.redo` | One capsule. A two-finger tap on the picture undoes too. |
| More | `editor.more` | Swaps the tray for Recent. |
| Copy | `export.copy` | The one peach control (`Theme.accentSoft`, words in `Theme.onAccent`), 56 points tall. |

On a phone on its side the row is a column at the trailing edge, with a round Copy at the bottom. On iPad it is
440 points wide and centered. The row rides above the keyboard, so Copy stays in reach while a note is typed.

The output size is a small label at the top of the picture.

## 3. The dock

The dock is one solid card under the picture: a tray above the tools. It takes its room from the canvas, so the
picture re-fits above it.

- At rest it is folded away. A tap on bare picture, or on the page around it, brings it up. The next such tap folds
  it. Opening a tool, picking a box, a line, an arrow or a note, and the action row's More bring it up too
  (`EditorModel.dockIsShown`).
- The canvas takes what the bars leave. Upright and on iPad the dock is an inset at the bottom, so when it comes up the picture re-fits above it; nothing is laid out under it. When a tool's options make the dock taller, the picture re-fits again, animated with the change. On a phone on its side the dock floats in the bottom corner over the picture, since the height is short: the picture keeps its size and lifts what is picked into view.
- Two fingers can still pan a zoomed picture.
- Crop needs no special fit: the picture is always above the dock, since all four corners must be in reach.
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
- Hide's Text or Area switch never cuts a name short. It shows the widest of three that fits beside the four styles:
  the symbols with the names, the names, then the symbols alone (`ViewThatFits` in `RedactScopeToggle`). VoiceOver
  reads the same either way. At the accessibility text sizes the switch takes a row of its own, the styles the next,
  and the tray scrolls to the colors.
- `ReadyTray`: a chip with how many details are hidden (a tap opens Hide), one line about the gestures, then None,
  the wallpapers, the gradients and All backdrops, each one tap and one undo step (`chooseBackdropWallpaper`,
  `chooseBackdropGradient`). With two or more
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
2. On a word the look found that is not hidden yet, with one screenshot or with Hide open: hides it at once as a
   text box over that word. It is one undo step, answers with a light haptic, and the box is picked, so the tray
   shows its options. With two or more screenshots and Hide not open, the word is left: the tap opens the screenshots
   instead, because those pictures are full of words.
3. With something picked, and one screenshot: lets go of it.
4. On a screenshot of several, not on a box and not on the backdrop: opens the screenshots
   (`EditorModel.openScreenshots`), even when the tap lands on a word or something else is picked. The dock comes up
   on their list, another one can be added, and the layout opens. A second tap leaves it open. Add does the same
   once there are two; with one screenshot Add still adds the next one.
5. On a line, an arrow or a note: picks it and opens that tool (`EditorModel.focus`). The first tap on a note does
   not start typing; the next tap does. The next drag follows the tool: Arrow draws an arrow, Draw draws a line.
6. On bare picture with one screenshot and no tool open: shows the dock, or folds it away.
7. On the backdrop, with no tool open: opens Backdrop, as in section 8.3.

A drag on the picture, with no tool open or with Hide open, draws a box and opens Hide. A drag that starts on a mark
keeps its mark meaning. With Arrow, Draw or Text open, the drag belongs to that tool. Backdrop still moves a
screenshot (`EditorModel.beginPictureMove`), and the handles still resize, turn and move one. A hold opens the menu
(section 4.1).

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

### 4.1 The hold menu

TestFlight feedback #41 asked for a simpler editor, a hold that opens a menu, and more motion. The dock already
answers the first. The hold is the second: a still finger on the picture for half a second opens a small menu at
the finger (`EditorModel.openHoldMenu`, `HoldMenuView`). It works with no tool open and with Backdrop, Draw, Arrow,
Text or Hide open. Crop keeps the finger for its handles. A hold on the picture of several also shows that
screenshot's handles while the tool stays open (`handlesWhileTool`); a tap on the backdrop lets them go.

| Item | Identifier | What it does (`chooseFromHoldMenu`) |
|---|---|---|
| Bring to front | `hold.bringToFront` | On a line, an arrow or a note: draws it over the screenshot's other marks (`EditorModel.bringToFront`). One undo step. |
| Send to back | `hold.sendToBack` | On a line, an arrow or a note: draws it under the screenshot's other marks (`EditorModel.sendToBack`). One undo step. |
| Arrow | `hold.arrow` | Adds an arrow whose head is on the held spot, picked. The tail runs down and to the left, or the other way where the canvas ends. |
| Text | `hold.text` | Adds a note centered on the spot and starts typing in it. |
| Pen | `hold.pen` | Opens Draw with the pen. |
| Hide area | `hold.hideArea` | Adds a box around the spot, inside the picture, picked. |
| Crop | `hold.crop` | Opens Crop. |
| Copy words | `hold.copyWords` | Copies the whole lines of the paragraph around the spot (`copyText(atCanvas:)`), within a sixth of the picture's height, and a QR code there. |
| Reset | `hold.resetImage` | On a screenshot of several moved, resized or turned by itself: puts it back at its arranged place, size and angle (`EditorModel.resetImage`). One undo step. |

- Bring to front and Send to back show only when the hold is on a line, an arrow or a note of the screenshot, and
  each only when it would change the order: a mark already on top has no Bring to front, one at the bottom no Send to
  back, and a lone mark neither (TestFlight report #50). They come first, since the hold is about the mark. The mark is
  the one drawn on top at the finger (`HoldMenu.mark`), so it follows the order after a change. A tap or a drag lands
  on that mark too (`docs/design/canvas-marks.md`, "Order"). VoiceOver has both as actions on each line, arrow and note (`markOrderActions`). The order:
  `docs/design/canvas-marks.md`, "Order".
- Copy words shows only when the hold is on a word the look found that no box hides, counted from a little way off
  since a finger is wider than a word is tall. A screenshot no look has read yet (a Recent just opened, or the share
  extension low on memory) always has it, so the words can still be copied.
- The menu is a solid card (`floatingCard`), three items to a row, so each is within a thumb's reach of the finger.
  It sits above the finger so the hand does not hide it, below where there is no room, and always whole on screen
  and off the dock (`HoldMenuView.frame`).
- It opens with a light haptic. A tap anywhere else on the canvas puts it away and changes nothing
  (`hold.close`). An undo, another screenshot made active, or a tool opened from the dock puts it away too.
- A hold over another screenshot of the edit makes that one active first. A hold on a highlighted word opens the
  menu too, so Copy words still copies it.
- Lift, then tap: the menu does not track a sliding finger. A slide would fight the drag that draws a box.
- VoiceOver users reach every tool in the dock; the menu is not the only way to anything but Copy words, and the
  close area is a button named Close menu.

### 4.2 Motion

Only where it says what happened, always through `.motion` and `.motionTransition` (which do nothing, or only
fade, with Reduce Motion), and never by rendering the picture each frame.

- The hold menu grows from the finger: a scale from the held spot with a short spring.
- A word a tap hid fades into its box: a coral patch over the word settles onto it and fades while the render with
  the box lands under it (`WordFadeView` in `SelectionOverlay`). One small view, animated by SwiftUI.
- The dock, the tray and the layout card already slide.

## 5. Text

Opening Text adds the placeholder note and starts typing in it at once: the keyboard is up and the placeholder is
selected. While the words are typed the tools step aside, the tray and the action row sit above the keyboard,
and the tray's edge has the button that puts the keyboard away.

## 6. Tests

- `Tests/ShottKitTests/OneThumbTests.swift`: a tap on a word is one box and one undo step, hidden words are not
  offered again, the dock toggles, a tap on a screenshot of several opens the screenshots, a tap on an arrow, a line
  or a note opens that tool, aligning a row turns Same size off and moves it, the two-finger tap and the double tap
  take their first tap back, and the hold menu: its items, Copy words only on a word, and each pick landing on the
  held spot.
- `UITests/OneThumbTests.swift`: the captures `OneThumb-rest`, `OneThumb-ready`, `OneThumb-word-tapped`,
  `OneThumb-hold-menu`, `OneThumb-hide`, `OneThumb-arrow`, `OneThumb-text-typing`, `OneThumb-backdrop` and `OneThumb-home`, and the
  check that the picture makes room: shorter from the bottom up with the dock up and with a tool open, and its old
  frame again once folded.
- UI tests launch with the dock up (`-uitest`), so they reach the tools. `-dockAtRest` keeps it folded as it is for
  everyone else.

## 7. Known limits

- In Draw the first finger of a two-finger tap can leave a dot, which the undo then takes away.
- Copy words reads a QR code only when the hold is on words next to it, or before the screenshot's words are read.
- The hold opens with no tool and with Backdrop, Draw, Arrow, Text, or Hide. Crop keeps the finger for its handles.
  The menu is section 4.1.

## 8. Interaction v2

Built on `feat/button-system`, from the owner's feedback on build 30: the tools were hard to find with the dock
folded, Crop had no clear way to finish, Share and Save were two steps away from Copy, and the Backdrop tray hid what
is used most behind More and cut its rows. The buttons are those of `docs/design/buttons.md`.

### 8.1 What is where

| Place | Holds | Notes |
|---|---|---|
| Top bar | Back on the left. On the right one ink export capsule: Copy (`Theme.ink`, words in `Theme.page`), with a chevron holding Share and Save to Photos. | Every way out is in one place. Copy is one tap; Share and Save are two. |
| Top bar in Crop | Cancel on the left, Done on the right. | They take the place of Back and the export group, so there is one way to leave the mode. |
| Picture | The canvas, with the output size at its top. | It takes what the bars leave, so it re-fits when the dock changes height. |
| Action row | Undo and Redo, Tools. | Under the picture, in reach of the thumb. Tools is the only way into the dock. |
| Dock | The tray over the tools. | Above the action row, in its own room, never over the picture. |

- On a phone on its side the top bar and the action row are one column at the trailing edge: Copy, Share and Save
  at the top (Done in Crop), then Undo, Redo and Tools. Back (Cancel in Crop) sits on the picture's top left
  corner.
- On iPad upright the top bar spans the window and the action row and the dock are 440 points wide. On its side, and in any window wider than it is tall, the chrome is the rail, so the picture keeps the height.
- The share extension has the same bars.
- Add a screenshot is a tool on the dock. Recent is a chip in the tray at rest. Each action is in one place.

Identifiers: `editor.done` (Back), `export.copy`, `export.menu`, `export.share`, `export.save`, `export.group`, `mode.cancel`,
`mode.done`, `dock.expand`, `dock.fold`, `editor.undo`, `editor.redo`, `ready.recent`, `editor.zoom`.

### 8.2 The states

| State | How to enter | How to leave |
|---|---|---|
| At rest (dock folded) | Open, or Tools while the dock is up. | Tools (`dock.expand`, "Show tools"), or a tap on bare picture. |
| Dock up, no tool | Tools, or a tap on bare picture. | Tools (`dock.fold`, "Hide tools"), or a tap on bare picture. |
| A tool open (Backdrop, Draw, Arrow, Text, Hide) | A tap on the tool. Backdrop: also a tap on the backdrop. Hold menu. | A tap on the open tool, or Tools, which also folds the dock (`EditorModel.foldDock`). |
| Crop (a mode) | A tap on Crop, or Crop in the hold menu. | Done keeps the crop and goes back to the dock. Cancel puts the crop and the turn back as they were when Crop opened, as one undo step (`cancelCrop`). Reset, on the tray, is there once something changed. |
| Typing a note | Opening Text, or a tap on the picked note. | The button on the tray's edge at the keyboard, as before. |

Tools is one button that says where the tools are. Its chevron points up when the dock is folded and down when it is
up. It is off in Crop and while a note is typed, since those end with their own buttons.

### 8.3 A tap on the backdrop

With no tool open and nothing picked, a tap on the backdrop (the canvas outside every screenshot's card, in an edit
that has a backdrop) brings the dock up with Backdrop open (`EditorModel.tapPicture`, `isOnBackdrop`).

- With a box, a line, an arrow or a note picked, the first tap only lets go of it.
- With Draw, Arrow, Text or Hide open the tap keeps the meaning it has there.
- A tap on a screenshot of several opens the screenshots. A tap on the only screenshot hides a word or shows the dock.
- With no backdrop nothing new happens.
- A double tap zooms, so the Backdrop its first tap opened closes again (`takeBackWordTap`).

### 8.4 The trays: what is used most is in view

A tool's first two rows hold its main choice, one tap away. More holds only what is tuned now and then.

**Backdrop** (`BackdropPanel`):

| Row | Holds |
|---|---|
| 1 | Every backdrop in one row that scrolls sideways (`backdrop.choices`): None, Your photo, the remembered photos, the wallpapers, the gradients, the colors and a custom color. It opens with the picked one in view. |
| 2 | Size and Inset, side by side. |
| More | Linear or Mesh, Swap and Rotate for a gradient, or the image blur; Shadow, Corners, Outer corners; the layout of several screenshots; Recenter; Aspect. |

The Solid, Colormix and Image switch is gone: one row holds them all.

**Nothing is cut.** Every row of a tray is 44 points tall, or a whole number of rows with their gaps (a slider is one
row: its name, the slider, its value). The tray's rows stop on a row's edge (`scrollTargetBehavior(.viewAligned)` in
`ToolTray`), so a scroll never leaves half a row at the top. At the accessibility text sizes a row's name sits above
its slider and the tray shows about one row.

The other tools already open on their main choice: Draw on the nibs and colors, Arrow on the styles and colors, Text
on the looks and colors, Hide on Text or Area, the styles and colors, Crop on the shapes.

### 8.5 Zoom

- A pinch zooms out to a tenth of the fitted size and in to 64 times, or until one pixel is 40 points wide when that
  is more (`ZoomRange`). Past an end the pinch is held back and the picture settles on the end with a spring.
- A double tap goes to twice the size at the tapped spot, and from any other zoom back to the fitted size.
- A chip with the percent (`editor.zoom`) shows during a pinch and for a moment after. A tap on it fits the picture.
- Below the fitted size the picture stays centered. Two fingers pan a zoomed picture, and bring the part under the
  dock into view.

### 8.6 Motion

All through `.motion` and `.motionTransition`, so Reduce Motion gets a fade or nothing. Nothing runs longer than
0.35 seconds, and the picture is never rendered per frame.

| What | Motion |
|---|---|
| A press on any button | A shrink to 0.96, snappy, 0.15 s. |
| The dock up or down | It slides from the bottom edge with a fade, snappy. Tools' chevron turns over. |
| Cancel and Done taking the top bar | A cross-fade, snappy, 0.25 s. |
| Done in Crop | The success haptic, and the picture settles to its new fit. |
| The tray's More | Its rows swap, snappy, 0.2 s. |
| A pinch past an end | The picture springs back to the end when the fingers lift. |
| The zoom chip | It fades in at once and out 2.5 s after the pinch. |

### 8.7 Not built yet

- Cancel and Done for typing a note. Typing still ends with the button on the tray's edge.
- A matched move between a tool's button and its tray, and a first-run hint on how to close a tool.
- A soft bound for a pan past the picture's edges, and a drag on the backdrop below the fitted size.

## 9. Current rules

Where an older section above disagrees, this section and section 8 win.

### The dock

- The six tools run in this order: Backdrop, Draw, Arrow, Text, Hide, Crop, each an ink symbol over its name. Add comes seventh while the edit has room for another screenshot (never in the share extension), and opens the photo picker. A dock with room shows all seven. A narrower one shows six and half of Add and scrolls sideways (`EditorTools.scrollingCellWidth`). On a phone on its side the seven are one column. The names go where the dock is too narrow (the rail, and the accessibility text sizes). A hold on a tool shows its name.
- A tool the edit already uses (a backdrop, a line, an arrow, a note, a hide, a crop or a turn) has a small ink dot on its symbol's corner (`EditorModel.isInUse`). The open tool sits on an ink ground, a pressed one on its own pastel.
- The action row is Undo and Redo, then Tools at the trailing edge. Tools is the one way into the dock, and the dock is an inset: the picture gets shorter from the bottom up when it comes up, and never sits under it.
- At rest the tray is one row: the hidden chip, the Recent chip when another edit exists, and the backdrops. A tool open shows its two option rows. Recent lists the other Recent edits and swaps the editor to one in place; its chip closes it again. The current edit is kept first.
- `LayoutChrome.fitting` is the one decision, and it reads the window size, so a turn or a resize picks the chrome again even when the size class does not change. The keyboard shrinks the view and not the window, so typing does not move the dock. `rail` is a window wider than it is tall, once it is at least 480 points wide: the top bar and the action row are a column at the trailing edge with Copy at the top, the tools run down that edge and the tray is a card beside them. The tray shrinks so it stays on screen. `wide` is a tall window at least 700 points wide: the bottom dock, 440 points wide and centered, and Home's column grows with the window up to 960. `stacked` is anything narrower and taller, a phone upright or a narrow pane.

### Hide

- The tray shows the picked box's options: the Text or Area switch (one tap anywhere on it flips it), the four styles as small icon buttons with the current one filled ink, then the row of color dots (pixelate takes no color, so it shows the strength slider). Blur's strength is behind More and Delete is at the tray's edge.
- With erase the first dot is a clear, slashed dot named None (`RedactStyle.clearTint`) instead of Gray: that tint adds no wash, so the box is only the ground around it.
- A tap on the blur or pixelate button that is already picked steps its strength (soft, middle, strong, then soft again; `EditorModel.nextStrength`), as one undo step.
- Every row of color dots (hide, draw, arrow, text) ends with a More colors dot (`MoreColorsDot`, a ring of hues). It opens the fuller set of colors (`RedactPalette`, a fixed grid, never the system color picker), and so does a hold on a color. A tint is a preset or a custom RGB (`RedactTint.custom`).
- A box moves with a drag and resizes from its corners. One finger draws, moves and resizes at any zoom; two fingers pan. The last choices are remembered.
- Copy words (`EditorModel.copyText(atCanvas:)`) copies the lines around the spot, whole, and a bar at the top offers Join lines and Open link.

### Backdrop

- The one row of backdrops has "Your photo" after None (`PhotosPicker`, which needs no Photos permission). It takes up to 6 photos at once, and the first one picked becomes the backdrop. Then come the remembered photos (a hold on one deletes it), the bundled wallpapers, the gradients and the colors. All of the photos and wallpapers share the Image Blur slider.
