# Editor redesign: tool bar, states, top bar, dark page, marks on the backdrop

Status: spec for plan 025, items 1 to 7. Written from the `ui-screenshots` of CI run 48012964455 (main at `13e47ed`).
It changes `App/` only, except section 5, which is the feel of work the canvas-marks engineer builds in `ShottKit/`.
Where this file and `AGENTS.md` disagree, change `AGENTS.md` as section 7 says, in the same commit as the code.

**Replaced in part by `one-thumb.md`.** The top bar, the tool sheets, the side columns and the bars next to a
picked mark are gone: one dock holds a tray and the six tools, and one action row holds Back, Undo, Redo, More and
Copy. The tools, their order, their symbols and their states below still hold.

## 0. What is wrong today

| Seen in | Problem |
|---|---|
| `1-Editor.png`, `Draw-pen.png` | Arrow is the third nib inside Draw. Nothing on the bar says "arrow". |
| `1-Editor.png` | No tool has a name. Draw is `pencil.tip.crop.circle`, which reads as an "A" in a ring. |
| `2-Label-added.png`, `2-Arrow-drawn.png` | In use is a 38 pt pastel disc. It reads as "selected", and there is no open state. |
| `1-Editor.png`, `Backdrop-dark.png` | The size label is cut to "1179 × 25...". |
| `Large-text-Editor.png` | Top bar symbols grow out of their 44 pt circles. Tool symbols stay 19 pt in a 100 pt bar. |
| `Editor-dark.png`, `Home-empty-dark.png` | Page `#141317` is near-black and cool. The light page is warm (issue #18). |
| `iPad-Tool-draw.png` | With a panel open on iPad the bar is gone, so changing tool takes Done and then a tap. |
| `Draw-pen.png` | The Draw sheet is 368 pt tall and its bottom third is empty. The image is small for no reason. |
| `1-Redact-panel.png` | The Hide panel already has "Find private", so the wand on the bar is a second copy of it. |

## 1. The tool bar

### 1.1 Tools and order

Six tools, the same order in every layout: **Backdrop, Draw, Arrow, Text, Hide, Crop**. Then Copy.
The order is look first (Backdrop), then the three marks (Draw, Arrow, Text), then Hide, then Crop.

The wand leaves the bar in every layout. It does not fit at 375 pt with six named tools (1.3), and "Find private" in
the Hide panel (`redact.auto`) is the same action. Private details are still hidden when a new screenshot opens.

`EditorTool` in `App/Editor/EditorModel.swift`:

```swift
enum EditorTool: String, CaseIterable, Identifiable {
    case backdrop, draw, arrow, text, redact, crop
```

| Tool | `rawValue` | `title` (the label) | `symbol` | `pastel` |
|---|---|---|---|---|
| Backdrop | `backdrop` | Backdrop | `rectangle.center.inset.filled` (kept) | lavender |
| Draw | `draw` | Draw | `scribble.variable` (new) | blush |
| Arrow | `arrow` | Arrow | `arrow.up.right` (new) | blush (Draw and Arrow are one family) |
| Text | `text` | Text | `textformat` (kept) | sky |
| Hide | `redact` | Hide | `eye.slash` (kept) | mint |
| Crop | `crop` | Crop | `crop` (kept) | mustard |

Draw's symbol changes because a pencil already means "edit the words" in `NoteBar`, and a scribble is what Draw makes.

### 1.2 Draw and Arrow split

- `DrawMode` becomes `pen, marker, eraser`. Delete the `.arrow` case, its nib in `DrawNib` and its branch in
  `DrawPanel`. `DrawModeRow` shows three nibs. A saved `SettingKey.drawMode` of `"arrow"` already falls back to `.pen`.
- The eraser still takes away lines and arrows. Its hint stays "Drag across a line or an arrow to take it away."
- New file `App/Editor/Panels/ArrowPanel.swift`, built like `TextPanel`: `PanelHeader` with
  `Theme.headline("Point ", bold: "at it")`, Delete (`arrow.delete`) while an arrow is picked, `PanelDoneButton`, then
  `ArrowStyleOptions`, then the "Add an arrow" button moved as it is from `DrawPanel` (`arrow.add`), then the hint
  (`arrow.hint`, text in 5.4). `EditorView.panel(for:)` returns it for `.arrow`.
- `panelHeight`: `.draw` 280 (was 368), `.arrow` 300. Both panels stay in their `ScrollView`, so the open color
  grid scrolls instead of growing the sheet.
- `EditorTool.howTo`: draw is "Draw with a pen or a marker. The eraser takes away a line or an arrow it touches."
  Arrow is "Drag to draw an arrow. Drag its ends to aim it and its middle to bend it."
- `EditorModel.isInUse`: `.draw` is `!strokes.isEmpty`, `.arrow` is `!arrows.isEmpty`.
- `Selection.tool`: `.arrow` returns `.arrow`, `.stroke` returns `.draw`.
- `isSelecting` adds `panel == .arrow`.
- `Canvas.drawingOverlays`: `ArrowOverlay` mounts when `panel == nil || panel == .arrow`. In `ArrowOverlay` the
  drawing surface mounts when `panel == .arrow`. In `StrokeOverlay`, `drawsHere` is `panel == .draw`.
- `tapInDraw`: a tap on an arrow while Draw is open opens the Arrow tool on it. Set `panel = .arrow` first, then
  `selection = .arrow(id)` (the `panel` observer drops a pick that is not its tool's). It is not a tap for
  analytics and does not call `open`. Delete `rememberDrawMode(.arrow)`.
- `ToolCoach.CoachDemo` gets a case for `.arrow`: `Image(systemName: "arrow.up.right")` at 56 pt, weight heavy,
  `Theme.accent`, with `.scaleEffect(0.3 + 0.7 * ease(phase / 0.6), anchor: .bottomLeading)` and
  `.opacity(ease(phase / 0.2))`.
- `tool_opened` gains the value `arrow`. Add it to `docs/analytics.md`.

### 1.3 Stacked (iPhone upright, a narrow iPad window)

One card, as today, at the bottom: `[ six tool cells ][ 4 pt ][ Copy ]`.

**The card.** `RoundedRectangle(cornerRadius: 26, style: .continuous)` with `floatingCard`, not a capsule: a cell's
ground at the first slot would stick out of a capsule's round end. Height 56 pt. Inner padding 6 pt left and right,
2 pt top and bottom. `maxWidth: LayoutStyle.barWidth` (440). Outer padding 16 pt sides, 8 pt bottom, as today.

**A tool cell** is 52 pt tall, at least 36 pt wide, and grows (`frame(maxWidth: .infinity)`), so the six share the
width equally. Top to bottom, in a `VStack(spacing: 1)` with 4 pt padding above and below:

1. The symbol: `.font(.system(size: 20, weight: .medium))` in a 24 pt tall frame.
2. The label: `Text(tool.title)`, `.font(.caption2.weight(.medium))`, `.lineLimit(1)`,
   `.minimumScaleFactor(0.8)`, `.dynamicTypeSize(...DynamicTypeSize.large)`. A bar's labels do not grow, as a tab
   bar's do not. Larger text is handled in 1.6.
3. The dot's slot: 5 pt tall, always there, so the cell never changes height (2.1).

Symbol and label are `Theme.ink`. HStack spacing between cells is 0.

**Copy** is the last item: the ink button of today (`copyButton`), 44 pt tall. It shows the symbol alone
(`doc.on.doc.fill`, a 44 pt ink circle) or the symbol and "Copy" (ink capsule, 14 pt side padding, about 88 pt wide).

**Which form.** Measure the card once and decide from its width. Do not put the tools in `ViewThatFits` (the note
in `toolBar` explains the iPad trap), and delete the `ViewThatFits` around Copy: with cells that grow, it would always
pick the word.

```swift
@State private var barWidth: CGFloat = 0
// on the card: .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
private var showsToolLabels: Bool { barWidth >= 324 && !dynamicTypeSize.isAccessibilitySize }
private var showsCopyWord: Bool { barWidth >= 388 && !dynamicTypeSize.isAccessibilitySize }
```

| Screen width | Card | Cell width | Labels | Copy |
|---|---|---|---|---|
| 320 (narrow iPad window) | 288 | 38 | hidden | symbol |
| 375 (iPhone SE, 13 mini) | 343 | 47 | shown ("Backdrop" scales to about 0.96) | symbol |
| 393, 402 (iPhone 15 to 17) | 361, 370 | 50, 52 | shown | symbol |
| 430, 440 (Plus, Pro Max) | 398, 408 | 49, 51 | shown | symbol and "Copy" |

Cell width is `(card − 12 − 4 − Copy) / 6`. With labels hidden a cell is the symbol centered and the dot's slot.

### 1.4 Rail (a phone on its side)

Right column, as today: a card 56 pt wide holding the six tools top to bottom, then 8 pt, then Copy.

- The card is `RoundedRectangle(cornerRadius: 26, style: .continuous)`, padding 6 pt top and bottom.
- A cell is 44 by 44 pt, symbol only at 20 pt medium, `VStack` spacing 2. No labels: six named cells are 312 pt and
  the screen is 375 pt tall with Copy still to fit. The dot sits inside the cell (2.1). A hold still shows the name.
- Copy is the symbol alone, a 44 pt ink circle centered under the card. Today's "Copy" capsule is 90 pt wide under
  a 56 pt column, so it sticks out to the left (`Landscape-Canvas.png`) and takes 34 pt of the image's width.
- Height: 6 × 44 + 5 × 2 + 12 + 8 + 44 = 338 pt. It fits 375 pt.
- The left column is unchanged: Back, stack, "+", undo and redo, then export at the bottom.

### 1.5 Wide (a regular iPad window)

The same card as stacked, 440 pt wide and centered: cells are 56 pt, labels show, Copy shows its word.

New: **the bar stays while a panel is open** (it is hidden today, `iPad-Tool-draw.png`). In
`EditorView.bottomBar`, the branch `else if let panel = model.panel` shows `toolBar` when `layout == .wide` (no
strip, no layout card), and keeps the clear spacer for stacked. A tap on another tool swaps the panel in one tap. A
tap on the open tool closes it. When the panel's column leaves the card less than 388 pt or 324 pt, the rules of 1.3
drop Copy's word, then the labels.

### 1.6 Accessibility text sizes

When `dynamicTypeSize.isAccessibilitySize`, in stacked and wide:

- Labels are hidden. Symbols are `.system(size: 26, weight: .semibold)`. Cells are 56 pt tall.
- The card is 64 pt tall. Replace `@ScaledMetric barHeight` with
  `dynamicTypeSize.isAccessibilitySize ? 64 : 56`. Today it scales to about 100 pt around 19 pt symbols.
- Copy is the symbol alone, in a 52 pt ink circle.
- The name comes from the hold: `ToolCoach` already shows `tool.title` at title3 with a demo. Do not add the Large
  Content Viewer; its hold would fight this one.
- Rail does not change with text size.

## 2. States

### 2.1 In use: a dot

- A 5 pt circle of `Theme.ink`, centered under the label, in the slot of 1.3. In rail, and wherever labels are
  hidden, it is centered 3 pt above the cell's bottom edge.
- Ink, not the tool's pastel and not coral: mint on the white card is 1.3:1 and coral is 2.8:1. Ink is 18.4:1 in
  light and 10.8:1 in dark, so the dot passes WCAG 1.4.11 (3:1) alone.
- It appears with `.transition(.scale.combined(with: .opacity))` under `.motion(value: isInUse)`. Reduce Motion
  gets no animation, as `motion` already does.
- Delete the pastel disc (`Circle().fill(tool.pastel.color).padding(3)`).
- It follows the active screenshot, as `isInUse` does today. Backdrop belongs to the whole edit.

### 2.2 Open

Seen where the bar and a panel show together (wide). The cell sits on
`RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.ink)` that fills the cell, and its symbol, label
and dot are `Theme.page`. This is the look "the current one" has everywhere else (`PastelSegmented`, the style
buttons). Contrast: 15.4:1 in light, 13.3:1 in dark. In stacked and rail the bar is hidden while a tool is open, so
this state is never drawn there. Animate with `.motion(.snappy(duration: 0.2), value: model.panel)`.

### 2.3 Pressed

While a finger is down: the cell sits on `RoundedRectangle(cornerRadius: 20, style: .continuous)` filled with
`tool.pastel.color`, and scales to 0.94. This is where each tool keeps its own pastel. Keep the gesture as it is
(`hold(tool).exclusively(before: tap(tool))`) and track the finger beside it:

```swift
@State private var pressed: EditorTool?
// on the cell:
.simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in pressed = tool }.onEnded { _ in pressed = nil })
```

An open cell that is pressed keeps its ink ground and only scales. Add
`.sensoryFeedback(.selection, trigger: model.panel)` on the bar.

### 2.4 Disabled

`EditorTools` takes `isEnabled: Bool`; `EditorView` passes `!(isCopying || didCopy || isSwitching)`. When false
the cells are at 0.4 opacity with `.allowsHitTesting(false)`, so a tap during the one second of "Copied" cannot open
a sheet over the way out. The dot dims with its cell.

### 2.5 The tap

```swift
private func tap(_ tool: EditorTool) -> some Gesture {
    TapGesture().onEnded { if model.panel == tool { model.panel = nil } else { model.open(tool) } }
}
```

`.accessibilityAction` does the same.

### 2.6 Accessibility

| | Value |
|---|---|
| Label | `tool.title` |
| Traits | `.isButton`, plus `.isSelected` while open |
| Value | "" / "In use" / "Open" / "Open, in use" |
| Hint | "Opens \(tool.title)", or "Closes \(tool.title)" while open |
| Custom action | "How it works" (kept) |
| Identifier | `tool.\(tool.rawValue)` |

### 2.7 Light and dark

| Part | Light | Dark (section 4) |
|---|---|---|
| Card | `#FFFFFF`, hairline `#E6DDD8` | `#3A3431`, hairline `#4D4541` |
| Symbol, label, dot | `#141416` | `#F6EFEA` |
| Open ground / its content | `#141416` / `#F3E9E4` | `#F6EFEA` / `#2A2523` |
| Pressed ground | the tool's light pastel | the tool's dark pastel |
| Copy | ink ground, page symbol | ink ground, page symbol |

Every color comes from `Theme`. No hex in `Toolbar.swift`.

## 3. The top bar

- **The size label leaves the top bar.** It goes under the picture in every layout, where rail already has it:
  `canvas.overlay(alignment: .bottom) { sizeLabel.padding(.bottom, 4) }` in the `.stacked` and `.wide` branches of
  `arranged` too, placed before the `safeAreaInset` calls. The canvas keeps a 24 pt margin (`EditorCanvas.margin`), so
  the label has its own room and is never cut.
- `sizeLabel` becomes: `.font(.caption2.weight(.medium).monospacedDigit())`,
  `.foregroundStyle(Theme.ink.opacity(Theme.mutedOpacity))`, `.padding(.horizontal, 8)`, `.padding(.vertical, 2)`,
  `.background(Theme.page.opacity(0.85), in: .capsule)`, `.dynamicTypeSize(...DynamicTypeSize.xxxLarge)`,
  `.allowsHitTesting(false)`. The ground keeps it readable when a zoomed picture runs under it. Remove
  `minimumScaleFactor`. The text, the accessibility label and `editor.size` stay.
- **The cluster** is `Back · stack · + · undo/redo · Spacer · export`. At 375 pt with every button showing it is
  300 pt of 343 pt, so nothing is squeezed. Delete the two `Spacer`s around the old label and keep one.
- **"+" matches its neighbors.** `AddImagesButton` paints `Theme.softFill` under its symbol, so in the top bar it is
  a gray disc among white ones (`1-Editor.png`). Give it `var isPlain = false`; when true it paints no ground of its
  own. The top bar and the rail pass `isPlain: true`. The strip's "+" keeps its soft ground.
- **Large text.** Put `.dynamicTypeSize(...DynamicTypeSize.xxxLarge)` on `topBar` and `controlRail`, so a symbol
  never outgrows its 44 pt circle (`Large-text-Editor.png`).
- Undo and redo stay as they are. Disabled stays at 0.6 opacity.

## 4. Dark appearance (issue #18)

The light page is a warm paper, `#F3E9E4`. The dark page is `#141317`, a cool near-black: a different app at night.
The dark page becomes the same paper in low light, a warm cocoa.

`App/Design/Theme.swift`:

```swift
static let page = Color(light: 0xF3E9E4, dark: 0x2A2523)
static let ink = Color(light: 0x141416, dark: 0xF6EFEA)
static let surface = Color(light: 0xFFFFFF, dark: 0x3A3431)
static let hairline = Color(light: 0xE6DDD8, dark: 0x4D4541)
```

`accent`, `danger` and the five dark pastels do not change.

| Pair (dark) | Contrast | Needs |
|---|---|---|
| Ink `#F6EFEA` on page `#2A2523` | 13.3:1 (was 16.4:1) | 7:1 AAA |
| Ink on surface `#3A3431` | 10.8:1 (was 14.3:1) | 7:1 AAA |
| Muted text (ink at 0.7) on page / on surface | 7.2:1 / 6.2:1 | 4.5:1 AA |
| Coral `#FF6B4A` on page / on surface (rings, handles) | 5.4:1 / 4.4:1 | 3:1 |
| Danger `#FF8A80` on surface / on a soft pill | 5.4:1 / 5.5:1 | 4.5:1 AA |
| Ink on dark lavender, mustard, mint, blush, sky | 7.4, 5.8, 7.5, 8.8, 7.5:1 | 4.5:1 AA |
| A white screenshot `#F7F7F7` against the page | 14.1:1 | it must still stand out |
| Surface against page | 1.24:1; the hairline is 1.62:1 | the hairline and the shadow carry the edge |

Also change, in the same commit:

- `Checkerboard` in `App/Editor/Canvas.swift`: `base` dark `0x332D2A`, `square` dark `0x443D39`.
- The site, which always matches the app: `#141317` becomes `#2A2523` in `site/index.html` (the dark
  `theme-color`) and in `site/src/index.css` (`--background`, `--primary-foreground`).
- The comment on `Theme.hairline` and on `enum Theme` ("near-black ink" stays true; the page is no longer black).
- `GoldenRenderTests` do not move: `Theme` is not in `ShottKit`. Every dark capture changes, which is the point.

Shadows stay as they are. On the lighter dark page the 0.14 card shadow and the 0.4 image shadow show again.

## 5. Marks on the backdrop

The engine (plan 025 item 5) draws lines, arrows and notes after the backdrop. This is how it must feel.

### 5.1 Where a touch lands

- With **Draw, Arrow or Text open** and a backdrop on, the whole picture takes the touch: the screenshots and the
  backdrop around them. `StrokeOverlay`, `ArrowOverlay` and `NoteOverlay` take touches over the full `displaySize`,
  not only `imageFrame`.
- A touch on the warm page outside the picture does nothing. Two fingers still pan and pinch.
- A line or an arrow that starts on the picture and runs off it keeps following the finger. It is cut at the
  picture's outer edge and nowhere else.
- With no backdrop, the picture is the screenshot, so marks stop at its edge as today.
- Hide does not change: a redaction box belongs to a screenshot, and a drag that starts on the backdrop with no
  panel open draws nothing.

### 5.2 What the canvas shows

- **No clip at the screenshot's edge**, in the live line under the finger, in the preview and in the export. A mark
  crosses the screenshot's rounded corners and its shadow, and lies over both. Marks are the top layer: strokes,
  then arrows, then notes, over every screenshot.
- **Every mark belongs to a screenshot**, the one that was active when it was made, and lives in that screenshot's
  pixel frame, which now runs past its edges. A mark on the backdrop moves and scales with its screenshot (drag in
  Backdrop, Size, Inset, layout, reorder), turns with it and is deleted with it. This is the engine's model
  (`docs/design/canvas-marks.md`): one frame per mark, no second "backdrop" frame. (Manager's decision on
  2026-12-09: the earlier "home" rule needed a second frame and hide rules for little gain.)
- A crop no longer cuts a mark. Cropping moves the screenshot's marks with its pixels.
- **Remove backdrop** keeps every mark. With no backdrop the picture is the screenshot, so a mark past its edge is cut
  at the picture's edge and comes back whole with the next backdrop.
- With several screenshots, a touch that starts on another screenshot makes it active, as today. A touch that starts
  on the backdrop leaves the active one alone. The coral ring stays on the active screenshot.

### 5.3 Picking

- A tap picks the topmost mark under it, anywhere on the picture: notes, then arrows, then lines. With no panel
  open, a redaction box comes next, then the screenshot (which becomes active).
- Reach is 14 pt around a line or an arrow (`ArrowOverlay.shaftReach`), at any zoom.
- With no panel open: a drag that starts on a mark moves it, a drag that starts on bare screenshot draws a hide box,
  and a drag that starts on bare backdrop does nothing.
- The picked mark's bar (`StrokeBar`, `ArrowBar`, `NoteBar`) sits beside it as today and is held inside the canvas
  by 8 pt, so a mark at the picture's edge never pushes its bar off screen. An arrow's three handles and a note's
  corner handle work on the backdrop as on the screenshot.
- A tap on an arrow while Draw is open opens Arrow on it (1.2). A tap on a line while Arrow is open does nothing:
  only `ArrowOverlay` is mounted there.
- The dot: Draw, Arrow and Text are in use when the active screenshot or the backdrop has a line, an arrow or a note.

### 5.4 Hints

The panel hint depends on `model.document.backdrop != nil`.

| Tool | With a backdrop | Without |
|---|---|---|
| Draw, pen or marker | "Draw anywhere, on the screenshot or the backdrop. Two fingers move and zoom. Tap a line to change it." | "Draw with one finger. Two fingers move and zoom. Tap a line to change it." |
| Arrow | "Drag anywhere to draw an arrow, from the backdrop too. Drag its ends to aim it and its middle to bend it." | "Drag to draw an arrow. Drag its ends to aim it and its middle to bend it." |
| Text | "Tap anywhere to add a note, on the backdrop too. Tap it again to edit, drag to move, drag its corner to size and turn." | "Tap to add a note. Tap it again to edit, drag to move, drag its corner to size and turn." |

Once, the first time Draw, Arrow or Text opens on an edit with a backdrop, a toast says "You can draw on the backdrop
too" (`hand.draw`, 3 seconds). New key `SettingKey.backdropMarksHint` in `SharedContainer.defaults`; add it to
`EditorModel.resetChoices`. Show it in `onChange(of: model.panel)`, after the line that clears the old toast.
VoiceOver labels on the drawing surfaces become "Drag to draw on the picture" and "Drag to erase".

## 6. Ten more improvements, by impact

1. **iPad: change tool in one tap.** `App/Editor/EditorView.swift`, `bottomBar`. The bar stays while a panel is open
   in `wide`, with the open state (1.5, 2.2).
2. **Give the picture back 68 to 88 pt.** `EditorModel.swift`, `panelHeight`: `.draw` 280, `.arrow` 300 (1.2). The
   canvas shrinks by the sheet's height, so the image is larger while drawing.
3. **Large text.** `EditorView.swift`: cap `topBar` and `controlRail` at `.xxxLarge`, and use the 64 pt bar with
   26 pt symbols (1.6, 3). Update `Large-text-Editor` expectations in `AccessibilityAuditTests` only if it fails.
4. **Shorter hints.** `TextPanel.hint` is three lines at 375 pt. Use the strings of 5.4 in `TextPanel.swift`,
   `ArrowPanel.swift` and `DrawMode.hint`. Show hints at `Theme.mutedOpacity`, so the controls lead.
5. **"+" in the top bar.** `App/Editor/ImageStrip.swift`, `AddImagesButton(isPlain:)` (section 3).
6. **Rail: Copy lines up.** `EditorView.toolRail`: `copyButton(showsWord: false)` (1.4).
7. **The first-run hint keeps off the image on a phone on its side.** `EditorView.topClearance` is 8 pt in rail, so
   "Drag on the image to hide something" covers the top of the screenshot (`Landscape-Canvas.png`). In rail, anchor
   `toastView` and `textResultBar` with `.overlay(alignment: .bottom)` and 8 pt bottom padding, and move in from the
   bottom edge. The size label hides while either shows.
8. **Home says the share sheet works.** `App/Home/HomeView.swift`: while `model.recents` is empty and not in the
   extension, one line under Photos and Files: "Or in any app, tap Share, then Edit in Shott." `.font(.footnote)`,
   `Theme.ink.opacity(Theme.mutedOpacity)`, centered, 16 pt above it. `Home-empty-dark.png` is two thirds empty.
9. **"Find private" says what it found.** `App/Editor/Panels/RedactPanel.swift`: the button calls
   `hidePrivateDetails(reportsNone: true)` as the wand did, so "Nothing private found" or "Hid 2 private details"
   shows. While `model.isScanning` its symbol is a `ProgressView` tinted ink and it is disabled.
10. **The coach covers the new bar.** `App/Editor/ToolCoach.swift`: bottom padding 88 becomes 96 in stacked and
    wide, and the Arrow demo is added (1.2). The hold stays the one place a symbol-only bar gives its names.

The core loop keeps its count: open (1), Backdrop (2), Done (3), Copy (4). Redact is open (1), drag, Copy (2).

## 7. AGENTS.md changes

In "UI rules", the editor bullet. Replace

> and one compact card bar (about 56 points) with the five tools in this order (Backdrop, Draw, Text, Hide, Crop) and
> auto-hide as plain ink symbols and an ink Copy capsule (the Copy symbol alone where the word does not fit, as on
> most phones upright). A tool the edit already uses (a backdrop, a line or an arrow, a note, a hide, a crop or turn)
> sits on a dot of its own pastel (`EditorModel.isInUse`).

with

> and one compact card bar (about 56 points) with the six tools in this order (Backdrop, Draw, Arrow, Text, Hide,
> Crop), each an ink symbol over its name, and an ink Copy button (the Copy symbol alone where the word does not fit,
> as on most phones upright). The names go where the bar is too narrow, in the rail and at accessibility text sizes; a
> hold on a tool shows its name. A tool the edit already uses (a backdrop, a line, an arrow, a note, a hide, a crop or
> turn) has a small ink dot under it (`EditorModel.isInUse`). The open tool sits on an ink ground, a pressed one on its
> own pastel. The output size sits under the picture, not in the top bar. Design: `docs/design/editor-redesign.md`.

The layout bullet. After "which stays about 440 points wide and centered" add

> and stays in view while a panel is open, so a tap on another tool swaps the panel

The Draw bullet. Replace "is one tool with four modes in a row of nibs (`DrawModeRow`): Pen, Marker, Arrow and
Eraser" with "is one tool with three modes in a row of nibs (`DrawModeRow`): Pen, Marker and Eraser". Replace "a tap
picks a line or an arrow" with "a tap picks a line, and a tap on an arrow opens the Arrow tool on it".

The arrow bullet. Replace "Draw's Arrow mode takes a drag on the image to draw one. A tap picks an arrow, in Draw or
with no panel open" with "Arrow is its own tool on the bar (`ArrowPanel`): with it open a drag draws one. A tap picks
an arrow, in Arrow, in Draw or with no panel open". Replace "The panel uses the same controls" with "The Arrow panel
uses the same controls".

The auto-hide bullet. Replace "the wand in the bar runs it again" with "Find private in the Hide panel runs it again".

The look bullet. After "near-black ink and one coral accent (`AccentColor`, #FF6B4A)" add

> In dark the page is a warm cocoa (#2A2523), never near-black.

Section 5 also changes "Architecture rules" (`Renderer.render`'s order, "clipped by the crop"). The canvas-marks
engineer writes those sentences with the engine.

## 8. UI test identifiers

| Identifier | Change |
|---|---|
| `tool.backdrop`, `tool.draw`, `tool.text`, `tool.redact`, `tool.crop` | stay |
| `tool.arrow` | new |
| `tool.coach` | stays |
| `editor.autoHide` | removed with the wand. Tests tap `tool.redact`, then `redact.auto` |
| `redact.auto`, `editor.addBox`, `redact.copy`, `redact.hint`, `redact.delete` | stay |
| `draw.mode.pen`, `draw.mode.marker`, `draw.mode.eraser` | stay |
| `draw.mode.arrow` | removed. Tests tap `tool.arrow` |
| `arrow.add`, `arrow.delete`, `arrow.hint`, `arrow.style.*`, `arrow.width` | stay, now in `ArrowPanel` |
| `draw.hint`, `stroke.delete`, `note.*`, `panel.done` | stay |
| `editor.size` | stays a static text; it is under the picture now |
| `export.copy`, `export.share`, `export.save`, `editor.done`, `editor.undo`, `editor.redo` | stay |
| `editor.stack`, `editor.addImages`, `strip.layout`, `editor.canvas`, `toast` | stay |

Tests to edit:

- `UITests/ArrowFlowTests.swift` (lines 19 to 25, 80 to 83, 112 to 113) and `UITests/IPadTests.swift` (175 to 178):
  replace "tap `tool.draw`, tap `draw.mode.arrow`" with "tap `tool.arrow`".
- `UITests/DrawFlowTests.swift` (line 28): the palette has pen, marker and eraser.
- `UITests/RedactFlowTests.swift` (312), `UITests/MultiImageFlowTests.swift` (81), `UITests/IPadTests.swift` (318):
  the wand becomes `tool.redact` then `redact.auto`, then `panel.done` where the test goes on in the bare editor.
- `UITests/AccessibilityAuditTests.swift` (9 to 10): add `("tool.arrow", "Arrow panel")`.
- `UITests/LandscapeTests.swift` (35) and `UITests/ShareExtensionTests.swift` (55): add `tool.arrow` to the lists.
- On iPad a tap on `tool.<x>` while its panel is open now closes it. No current test does this.
- `Tests/ShottKitTests/EditorModelTests.swift` (56): `[.backdrop, .draw, .arrow, .text, .redact, .crop]`, and
  the in-use test gains a line and an arrow as two tools.
- `Tests/ShottKitTests/DrawEditingTests.swift` (130): expect `model.panel == .arrow`, not `drawMode == .arrow`.
- New unit test: a tap on the open tool closes it, and `isInUse(.draw)` is false for an edit with only an arrow.
- Keep every capture name. `scripts/appstore_screens.py` picks captures by name.
