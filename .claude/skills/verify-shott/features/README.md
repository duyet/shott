# Shott verification map

The maintained list of what a user can do in Shott and how to prove each with XCUITest on CI. Read this index, then
the feature file, before driving. Keep it in step with the app: `/pstack:maintain-verification-skill`.

## Baseline preconditions

- A pushed branch (never `main`); `verify.sh launch <branch> ShottUITests/<Class>` (see `../SKILL.md`).
- Every test launches a fresh app with `-uitest` (animations off, defaults reset) and usually `-fixture` (the synthetic
  chat screenshot). No state carries over between tests except the simulator's orientation and its Photos library.
- iPhone simulator for every class but `IPadTests`, which runs alone on an iPad.

## Driving conventions

- Accessibility identifiers first, then accessibility labels; coordinates only inside the picture (`surface.frame`).
- Wait on the asserted state (`waitForExistence`, the helpers in `UITests/XCUIElement+Wait.swift`), never `sleep`.
- Capture with `XCTAttachment(screenshot:)`, `lifetime = .keepAlways`, named after the step; add " dark" for dark.

## Proof and skip reporting

- Proof is the run id, `summary.txt` listing the test as passed (not only on retry) and the captures before and after
  the action, from `verify.sh evidence`.
- A journey that cannot run (no runner, a precondition the fixture lacks) is reported as not verified, with the reason
  in the feature's Gotchas. Never weaken a journey to make it pass.

## Feature entry contract

Each file: an H1 and one paragraph, then exactly `Sub-features`, `How to get to it (user POV)`,
`Driving it with XCUITest on CI`, `Gotchas`.

## Features

- [Open and copy](./open-and-copy.md): Home's Photos, Paste, Files and Recent, then Copy back to Home.
- [Backdrop](./backdrop.md): gradients, wallpapers, your photo, padding and corners.
- [Hide](./hide.md): blur, pixelate, solid and erase boxes; text or area; auto-hide of private details.
- [Arrow](./arrow.md): draw, restyle, bend, delete; the dock's in-use dot.
- [Text](./text.md): add a note, type on the canvas, style and size it.
- [Draw](./draw.md): pen, marker, eraser; pick, restyle and delete a line; lines on the backdrop (`DrawFlowTests`).
- [Crop and turn](./crop.md): crop mode with Cancel and Done, rotate, aspect shapes (no class of its own).
- [Several screenshots](./several-screenshots.md): the strip, layouts, moving one screenshot (`MultiImageFlowTests`, `-fixtureSeveral`).
- [Share extension](./share-extension.md): "Edit in Shott" from Photos, then Copy and Recent (`ShareExtensionTests`).
- [Landscape](./landscape.md): Home and the editor's rail layout on a phone on its side (`LandscapeTests`).
- [iPad](./ipad.md): the dock layout on a 13-inch iPad and the iPad store captures (`IPadTests`).

Not yet mapped: the accessibility audit (`AccessibilityAuditTests`, which runs Xcode's audit on Home, Settings and each
tool panel and prints findings; no feature file says how to read it), the one-thumb dock rules (`OneThumbTests`), the
visual tour (`VisualTourTests`) and the launch film (`FilmCaptureTests`, `-f film=true`).
