# Hide

Hides private details with boxes that burn in only when the picture is rendered: blur, pixelate, solid or erase, over
the whole area or only the words in it. A new screenshot opens with emails, phones, cards and keys already hidden.

## Sub-features

- `hide.draw`: with no tool open, a drag on the picture draws a box.
- `hide.style`: blur, pixelate, solid, erase; strength; tint.
- `hide.scope`: Text (word boxes) or Area.
- `hide.auto`: private details hidden on open (`-fixturePrivate` adds an email line); Find private runs it again.
- `hide.delete`: the box bar's Delete.

## How to get to it (user POV)

- The Hide tool in the dock, or a drag on bare picture; a hold menu offers "Hide area".

## Driving it with XCUITest on CI

Preconditions: `["-fixture", "-uitest"]`, or add `-fixturePrivate` for auto-hide.
- Draw: drag across a chat bubble on the picture. Result: a box appears with its bar; `redact.delete` exists.
- Style: tap `redact.style.pixelate`, then `redact.style.solid`. Result: the chosen button is selected; capture each.
- Scope: tap `redact.scope`. Result: it flips between Text and Area.
- Auto: launch with `-fixturePrivate`. Result: one box exists before any tap; `tool.redact` reads "In use".
- Class: `RedactFlowTests`.

## Gotchas

- The real promise is that the exported pixels are covered. UI captures show the preview; the export path is proven by
  the unit tests (`RenderExportTests`, `RedactTests`) and the redaction property check
  (`.claude/skills/verify-redaction-burn-in`). Name both when you claim a hide works.
- Vision reads the fixture's words; a slow runner can take seconds before auto-hide boxes appear: wait for them.
