# Plan 015: Switching a text box to Area hides the box the user drew, not the shrunken outline

> **Executor instructions**: Follow this plan step by step. Run every verification and confirm the expected
> result before the next step. If anything in "STOP conditions" occurs, stop and report. Do not improvise.
> The swarm manager maintains `plans/README.md`; report your result to the manager.
>
> **Drift check (run first)**: `git diff --stat bc7bbed..HEAD -- ShottKit/Document/Models.swift ShottKit/Render/Orientation.swift App/Editor/EditorModel.swift Tests/ShottKitTests`
> If an in-scope file changed since this plan was written, compare the "Current state" excerpts with the live
> code first. A mismatch is a STOP condition.

## Status

- **Priority**: P1
- **Effort**: M
- **Risk**: MED
- **Depends on**: none
- **Category**: security
- **Planned at**: commit `bc7bbed`, 2026-12-04
- **Worker**: W2 (editor model)

## Why this matters

A new box hides text by default. It shrinks to the words Vision found. When Vision misses a line, Shott warns
"Hid only the words Shott found. Choose Area to hide the whole box." But choosing Area hides only the shrunken
outline, because the drawn rect was thrown away. The missed line stays readable in the exported image, and the
app's own advice led the user there. This is a privacy hole in the core loop.

## Current state

`ShottKit/Document/Models.swift:183-215` is the box. It has no field for what was drawn:

```swift
struct Redaction: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    var rect: PixelRect
    var style: RedactStyle
    var target: RedactTarget
    var tint: RedactTint
    var strength: Double
    ...
    private enum CodingKeys: String, CodingKey { case id, rect, style, target, tint, strength }
    init(from decoder: any Decoder) throws {
        ...
        tint = try c.decodeIfPresent(RedactTint.self, forKey: .tint) ?? .gray
        strength = min(max(try c.decodeIfPresent(Double.self, forKey: .strength) ?? 1, 0), 1)
    }
}
```

`App/Editor/EditorModel.swift:487-499` stores the fitted outline and drops `rect`:

```swift
func redact(_ rect: PixelRect) async {
    await placing { [self] in
        let target = await target(for: redactScope, over: rect)
        let fit = fitted(rect, to: target)
        warnIfSparse(fit, in: rect)
        let redaction = Redaction(
            rect: fit, style: redactStyle, target: target, tint: redactTint,
            strength: redactStrength)
```

`EditorModel.swift:539-552` switches scope from the shrunken rect:

```swift
guard let selected = selectedRedaction, RedactScope(selected.target) != scope else { return }
let target = await target(for: scope, over: selected.rect)
let rect = fitted(selected.rect, to: target)
```

`fitted` (`:613-617`) returns the rect unchanged for `.area`. `finishReshape` (`:571-589`) re-reads the words of a
moved text box from `current.rect`. `ShottKit/Render/Orientation.swift:18-25` turns `rect` and the word boxes on a
quarter turn. The automatic scan (`scanForPrivateDetails`, `EditorModel.swift:637-685`) builds text boxes with no
drawn area.

Rules (`AGENTS.md`): "`ShottKit/Document/Models.swift` is the single source of the data shape. Change it first,
then its callers." "`ShotDocument` is a value." A text box with no words covers its whole area.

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
- `ShottKit/Document/Models.swift` (first)
- `ShottKit/Render/Orientation.swift`
- `App/Editor/EditorModel.swift`
- `Tests/ShottKitTests/EditorModelTests.swift`, `Tests/ShottKitTests/OrientationTests.swift`
- `Tests/ShottKitTests/RedactionDrawnTests.swift` (create)

**Out of scope**: `ShottKit/Render/Renderer.swift` and `ShottKit/Redact/` (rendering does not read the new field), `ShottKit/Recents/RecentStore.swift` (it encodes `DocumentState`, so the field is saved with no change there).

## Git workflow

- The swarm works on `main` in the shared checkout. Touch only your in-scope files. Take the git lock the manager names (`flock`) around every git command.
- Semantic commits, simple English. Example from this repo: `fix(backdrop): build the swatch row before the scroll reader`.
- Do not push, tag or release unless the manager told you to. Never force-push `main`. No PRs.

## Steps

### Step 1: The data shape

In `Redaction` add `var drawn: PixelRect?` with the doc comment "The area the user drew or last shaped, kept for a
text box so Area can hide all of it. Nil for a box Shott placed itself and for an area box." Add `drawn: PixelRect? = nil`
as the last `init` parameter, add `drawn` to `CodingKeys`, and decode it with `decodeIfPresent`. Older saved edits
have no key and decode to nil.

### Step 2: Turns

In `Orientation.rotateCW(_ redaction:in:)` also turn `drawn`: `turned.drawn = redaction.drawn.map { rotateCW($0, in: size) }`.
Add a case to `OrientationTests.swift`: four turns of a text box with a `drawn` rect return the original value.

### Step 3: The editor keeps and uses it

In `EditorModel`:

- `redact(_:)`: pass `drawn: rect` when `target` is `.text`, nil when it is `.area`.
- `chooseRedactScope(_:)`: let `whole = selected.drawn ?? selected.rect`. Read the target over `whole`, fit `whole`, call `warnIfSparse(rect, in: whole)`. In the update set `$0.drawn = (scope == .text && target is .text) ? whole : nil` (write it with a `case .text = target` check). The result: Text to Area restores the drawn area, and Area to Text and back never shrinks the box.
- `finishReshape()`: the user's reshaped rect is the new drawn area. Before refitting, capture `let shaped = current.rect`, read the target over `shaped`, and set `$0.drawn = shaped` when the new target is `.text`, nil otherwise.
- Do not touch `scanForPrivateDetails`: its boxes keep `drawn == nil`, and Area on them covers the outline as today.

### Step 4: Tests

Create `Tests/ShottKitTests/RedactionDrawnTests.swift` (Swift Testing; build fixtures in code as `Tests/ShottKitTests/Fixtures.swift` does):

- A `Redaction` with `drawn` round-trips through `JSONEncoder` and `JSONDecoder`.
- JSON without a `drawn` key decodes with `drawn == nil` (copy the "before strengths" JSON test in `RedactTests.swift` around line 289 as the pattern).

In `EditorModelTests.swift` (pattern: the existing scope tests near lines 535-590):

- Draw a loose rect over a text fixture with scope Text, then `chooseRedactScope(.area)`: the box's rect equals the drawn rect and `drawn` is nil.
- Text, Area, Text, Area: the final rect equals the drawn rect.
- Replace the weak check in `aTextBoxThatFoundLittleSaysSo` (it only checks the message contains "Area") with: after the notice, choosing Area makes `isSparse` false for the box.

**Verify**: one CI run green; the new tests appear in the unit test log.

## Done criteria

- [ ] `grep -n "drawn" ShottKit/Document/Models.swift ShottKit/Render/Orientation.swift App/Editor/EditorModel.swift` matches in all three
- [ ] CI green with the new tests
- [ ] `scripts/check-rules.sh` prints `rules ok`
- [ ] Only in-scope files changed

## STOP conditions

- The code at the locations in "Current state" does not match the excerpts.
- A verification fails twice after a reasonable fix attempt.
- The fix needs a file outside the in-scope list (another worker owns it). Report the exact change you need.
- A `RecentStoreTests` or `RenderPerfTests` case fails because `Redaction` equality now includes `drawn` (the render cache keys on the redactions). Report it; do not exclude the field from `Equatable` on your own.

## Maintenance notes

- `RenderCache` keys the burn on `[Redaction]`. `drawn` changes only together with `rect` or `target`, so it adds no extra cache misses.
- Plan 016 edits the same `EditorModel.swift`. Same worker; land 015 first.
