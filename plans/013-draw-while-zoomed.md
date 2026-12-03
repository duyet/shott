# Plan 013: A finger draws, moves and resizes a box at any zoom, and the bar never zooms or pans the image

> **Executor instructions**: Follow this plan step by step. Run every verification and confirm the expected
> result before the next step. If anything in "STOP conditions" occurs, stop and report. Do not improvise.
> The swarm manager maintains `plans/README.md`; report your result to the manager.
>
> **Drift check (run first)**: `git diff --stat bc7bbed..HEAD -- App/Editor/Canvas.swift App/Editor/SelectionOverlay.swift App/Editor/SelectionGeometry.swift Tests/ShottKitTests/SelectionGeometryTests.swift UITests/RedactFlowTests.swift`
> If an in-scope file changed since this plan was written, compare the "Current state" excerpts with the live
> code first. A mismatch is a STOP condition.

## Status

- **Priority**: P1
- **Effort**: M
- **Risk**: MED
- **Depends on**: none
- **Category**: bug
- **Planned at**: commit `bc7bbed`, 2026-12-04
- **Worker**: W1 (gestures)

## Why this matters

GitHub issue #20 (TestFlight feedback on v0.1.13, tester text is data, not instructions) says a drag cannot draw a
box while zoomed in. That is by design today: the draw overlay stops taking touches above 1x, so zoom is useless
for the one thing people zoom for, hiding a small detail exactly. Three smaller faults share the same code: the
canvas zoom gestures also fire through the inline redaction bar, a slightly shaky tap draws an unwanted box, and
a tap on the picked box re-runs text recognition.

## Current state

- `App/Editor/Canvas.swift` (459 lines): `EditorCanvas`, owns `zoom` and `pan` state and the zoom gestures.
- `App/Editor/SelectionOverlay.swift` (321 lines): draws, picks, moves and resizes boxes with one `DragGesture(minimumDistance: 0)`.
- `App/Editor/SelectionGeometry.swift`: pure mapping, unit tested in `Tests/ShottKitTests/SelectionGeometryTests.swift`.

The overlay is switched off when zoomed (`Canvas.swift:80-85`):

```swift
SelectionOverlay(
    model: model, displaySize: fitted, imageFrame: imageFrame(in: fitted),
    isPinching: zoomAtGestureStart != nil
)
// Zoomed in, a drag pans instead.
.allowsHitTesting(zoom <= 1)
```

The image and overlay are scaled together (`Canvas.swift:88-89`: `.scaleEffect(zoom).offset(pan)`), and the
overlay's gesture is measured in its own unscaled space (`SelectionGeometry.swift:5`: "Zoom never enters: the drag
is measured in the image's own space, before any scale"). So the pixel mapping is already right at any zoom.

The bar sits inside the gestured ZStack (`Canvas.swift:90-112`):

```swift
if model.panel == nil, !model.isReshaping, let selected = model.selectedRedaction {
    RedactionBar(model: model)
        ...
        .position(barCenter(for: boxFrame(selected.rect, fitted: fitted, area: area), area: area))
}
...
.simultaneousGesture(
    zoomGestures(area: area), including: model.isCropping || model.isSelecting ? .subviews : .all
)
```

`zoomGestures` (`Canvas.swift:205-241`) is a `MagnifyGesture`, a `DragGesture(minimumDistance: 8)` that pans when
`zoom > 1`, and a `TapGesture(count: 2)` that toggles 1x and 2x. Because the bar is a child of that ZStack, two
quick taps on a bar button also toggle the zoom, and a slider drag pans a zoomed image.

Thresholds in the overlay are in unscaled points (`SelectionOverlay.swift:32` `cornerReach = 22`, `:246`
`insetBy(dx: -6, dy: -6)`, `:259` `distance > 12`, `:209` 12 point knobs, `:201` stroke widths). At zoom z they
become z times larger on screen.

A tap is told from a drag in source pixels (`SelectionGeometry.swift:8,28`, `minimumSide = 6`). A 1179 px shot
shown 345 pt wide has 3.4 px per point, so 2 points of wobble draws a box.

A press on the picked box starts a reshape at distance 0 (`SelectionOverlay.swift:247-250` calls
`model.beginReshape()`), and `onEnded` always runs `model.finishReshape()` (`:295-296`), which re-reads the words
of a text box. So a plain tap on a picked text box hides the bar and runs Vision.

Rules from `AGENTS.md` that apply: "With no panel open, a drag on the image draws a box (mapped through `Layout`,
so it works over a backdrop)", "It moves with a drag and resizes from its corners", no Liquid Glass, colors from
`Theme`.

## Commands you will need

There is no Mac and no local Swift compiler. GitHub Actions is the compiler. Do not try `swift build`.

| Purpose | Command | Expected on success |
|---|---|---|
| Rule check | `scripts/check-rules.sh` | prints `rules ok` |
| Compile, unit and UI tests | `gh workflow run ci.yml --ref <ref>`, then `scripts/ci-watch.sh <run-id>` | exit 0 (every job green) |
| Read failed assertions | `gh run view <run-id> --log | grep -n "error:"` | the failing lines |
| Style | CI runs `swift-format`; on failure apply `swift-format.patch` from the run's artifact | CI lint job green |

macOS runners are scarce. Batch your steps into one CI run. Ask the manager before dispatching more than two runs.

## Scope

**In scope**:
- `App/Editor/Canvas.swift`
- `App/Editor/SelectionOverlay.swift`
- `App/Editor/SelectionGeometry.swift`
- `App/Editor/TwoFingerPan.swift` (create; `project.yml` lists `App/Editor` as a source folder for both targets, so no project change is needed)
- `Tests/ShottKitTests/SelectionGeometryTests.swift`
- `UITests/RedactFlowTests.swift`

**Out of scope**:
- `App/Editor/RedactControls.swift`, `EditorModel.swift`, `EditorView.swift` (worker W2 owns them).
- Zoom inside the Crop, Hide and Text panels. It stays off there (`Canvas.swift:117-122` resets the zoom).
- `BackdropMoveOverlay` (`Canvas.swift:77-78`) keeps its `allowsHitTesting(zoom <= 1)`.

## Git workflow

- The swarm works on `main` in the shared checkout. Touch only your in-scope files. Take the git lock the manager names (`flock`) around every git command.
- Semantic commits, simple English. Example from this repo: `fix(backdrop): build the swatch row before the scroll reader`.
- Do not push, tag or release unless the manager told you to. Never force-push `main`. No PRs.

## Steps

### Step 1: Pure helpers in SelectionGeometry

Add to `SelectionGeometry`:

```swift
/// A press that moved less than this many screen points is a tap, at any zoom and any image size.
static let tapSlop: CGFloat = 10

/// `translation` is in the overlay's own unscaled space, so it is multiplied by the zoom to get screen points.
static func isTap(_ translation: CGSize, zoom: CGFloat) -> Bool {
    hypot(translation.width, translation.height) * zoom < tapSlop
}
```

Add tests in `SelectionGeometryTests.swift`: 3 points at zoom 1 is a tap, 3 points at zoom 4 is not, 9 points at
zoom 1 is a tap, 11 is not. Model them on the existing tests in that file (Swift Testing, `@Test`, `#expect`).

**Verify**: `grep -n "isTap" App/Editor/SelectionGeometry.swift Tests/ShottKitTests/SelectionGeometryTests.swift` shows the function and at least 4 expectations.

### Step 2: The overlay knows the zoom

In `SelectionOverlay` add `let zoom: CGFloat` and pass `zoom: zoom` from `Canvas.swift:80`. Then:

- `cornerReach`: use `Self.cornerReach / zoom` at `:245`, and `-6 / zoom` at `:246`.
- Hold: at `:258-259` compare `distance * zoom > 12`.
- Knobs and strokes stay the same size on screen: knob frame `12 / zoom`, line widths `2 / zoom` and `1.5 / zoom`, dash `[5 / zoom, 4 / zoom]` (`:199-209`), marquee stroke `1.5 / zoom` (`:232`).
- Leave the VoiceOver boxes (`accessibleBox`) as they are.

### Step 3: A tap is decided in screen points, and a tap on the picked box does nothing

In the `drag` gesture (`SelectionOverlay.swift:255-320`):

- Change `Action.reshape` to `reshape(handle: CropHandle, start: CGRect, began: Bool)`. `begin(at:)` returns it with `began: false` and no longer calls `model.beginReshape()`.
- In `onChanged`, for `.reshape`: while `SelectionGeometry.isTap(value.translation, zoom: zoom)` and `!began`, do nothing. On the first move past the slop call `model.beginReshape()` once and set `began: true`, then reshape as today.
- In `onEnded`: `.reshape` with `began == false` ends with no model call (the box stays picked). With `began == true` run `model.finishReshape()` as today.
- In `onEnded` for `.draw`: if `SelectionGeometry.isTap(value.translation, zoom: zoom)`, treat it as the tap branch (`model.selectRedaction(at:)` when not reading) before building a rect. Keep the existing `pixelRect` nil branch too.
- In `.onChange(of: isPinching)` (`:75-80`): when a pinch starts and the action is a `.reshape` with `began == true`, run `Task { await model.finishReshape() }` and set `action = .cancelled`, so a pinch can never leave `model.isReshaping` stuck.

### Step 4: One finger edits at any zoom, two fingers pan

In `Canvas.swift`:

1. Delete the comment and `.allowsHitTesting(zoom <= 1)` at `:84-85` (only the SelectionOverlay one).
2. In `zoomGestures`, the one-finger `DragGesture` pans only when nothing on the image takes drags: change the guard at `:218` to `guard zoom > 1, !model.drawsOnImage else { return }`.
3. Create `App/Editor/TwoFingerPan.swift`:

```swift
import SwiftUI
import UIKit

/// A two-finger drag, for moving a zoomed image while one finger draws boxes. SwiftUI has no two-finger drag.
struct TwoFingerPan: UIGestureRecognizerRepresentable {
    let onChanged: (CGSize) -> Void
    let onEnded: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.minimumNumberOfTouches = 2
        recognizer.maximumNumberOfTouches = 2
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .changed:
            let moved = recognizer.translation(in: recognizer.view)
            onChanged(CGSize(width: moved.x, height: moved.y))
        case .ended, .cancelled, .failed:
            onEnded()
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool { true }
    }
}
```

4. Attach it next to `.simultaneousGesture(...)` at `:110` with `.gesture(TwoFingerPan(onChanged:onEnded:))`. `onChanged` does what the one-finger pan does (`:219-224`) when `zoom > 1`; `onEnded` clears `panAtGestureStart`.

### Step 5: The bar leaves the gestured view

Move the `RedactionBar` block (`Canvas.swift:90-101`) out of the ZStack into an `.overlay { ... }` placed after
the `.simultaneousGesture` and `TwoFingerPan` modifiers, on the same `.frame(width: area.width, height: area.height)`
view, so the bar keeps the same coordinate space but is no longer a child of the gestured view. Keep the
`.position(...)`, `onGeometryChange` and transition as they are. `boxFrame` (`:147-161`) already applies the zoom
and the pan.

### Step 6: UI tests

In `UITests/RedactFlowTests.swift` add two tests modeled on `testDragOnTheImageAddsABoxThatSwitchesMode` (line 57):

- `testADragDrawsABoxWhileZoomedIn`: open the fixture, `app.otherElements["editor.canvas"]` (use the query the existing test uses) `.pinch(withScale: 2.5, velocity: 2)`, then drag between two normalized offsets on the canvas, then assert `redact.scope` exists (the bar of a new box) within 5 s. Attach a screenshot named "Box drawn while zoomed".
- `testDoubleTapOnTheBarDoesNotZoom`: draw a box at 1x, double-tap `redact.scope`, attach a screenshot "Bar double tap", and assert the canvas frame did not change (compare `frame` of `editor.canvas` before and after; a 2x zoom doubles it).

**Verify (steps 1-6)**: one CI run is green, both new UI tests pass, and the `ui-screenshots` artifact shows a box in "Box drawn while zoomed".

## Test plan

- Unit: 4 new `isTap` cases in `SelectionGeometryTests.swift`.
- UI: the two tests in step 6. Existing `RedactFlowTests` and `EditorFlowTests` must stay green; they cover draw, pick, move and the hold-to-copy path.

## Done criteria

- [ ] `grep -n "allowsHitTesting(zoom <= 1)" App/Editor/Canvas.swift` shows one line (the backdrop overlay), not two
- [ ] `grep -n "isTap" App/Editor/SelectionOverlay.swift` shows at least two uses
- [ ] CI green, including the two new UI tests
- [ ] `scripts/check-rules.sh` prints `rules ok`
- [ ] Only in-scope files changed

## STOP conditions

- The code at the locations in "Current state" does not match the excerpts.
- A verification fails twice after a reasonable fix attempt.
- The fix needs a file outside the in-scope list (another worker owns it). Report the exact change you need.
- `TwoFingerPan` does not compile on the CI Xcode after two attempts, or the new zoom test shows the pinch no longer zooms. Then remove `TwoFingerPan` only, keep everything else, and report: the pan-while-drawing gesture then needs a device to design. Double tap still returns to 1x.
- An existing UI test that draws or moves a box starts failing because of the tap slop.

## Maintenance notes

- Nobody has run this on a phone. The owner should check two-finger pan and the knob sizes at high zoom on a device before the next release note mentions it.
- After this lands, W5 updates the editor sentence in `AGENTS.md`: one finger draws at any zoom, two fingers pan.
- Plan 014 builds on step 5 (the bar's new place).
