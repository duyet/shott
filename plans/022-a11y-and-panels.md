# Plan 022: The tool buttons work with VoiceOver and Switch Control, the audit can fail, and panel labels fit at large text

> **Executor instructions**: Follow this plan step by step. Run every verification and confirm the expected
> result before the next step. If anything in "STOP conditions" occurs, stop and report. Do not improvise.
> The swarm manager maintains `plans/README.md`; report your result to the manager.
>
> **Drift check (run first)**: `git diff --stat bc7bbed..HEAD -- App/Editor/Toolbar.swift App/Editor/Panels/BackdropPanel.swift App/Design UITests/AccessibilityAuditTests.swift`
> If an in-scope file changed since this plan was written, compare the "Current state" excerpts with the live
> code first. A mismatch is a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: bug
- **Planned at**: commit `bc7bbed`, 2026-12-04
- **Worker**: W6 (design and panels)

## Why this matters

The four tools are the door to every feature, and they are images with a gesture, not buttons. An assistive
technology activates an element through its default action, which these do not declare. CI cannot see it because
XCUITest taps by touch. The accessibility audit in CI prints issues and always passes, so the v0.1.13
accessibility pass (commit `d3e01ab`) can regress with no signal. At large text two panel controls clip.

## Current state

`App/Editor/Toolbar.swift:34-45`:

```swift
ForEach(EditorTool.allCases) { tool in
    Image(systemName: tool.symbol)
        ...
        .contentShape(.rect)
        .gesture(hold(tool).exclusively(before: tap(tool)))
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(tool.title)
        .accessibilityHint("Hold to see how \(tool.title) works")
        .accessibilityIdentifier("tool.\(tool.rawValue)")
}
```

The same pattern done right is in `App/Editor/RedactControls.swift:174-178` (a gesture plus
`.accessibilityAction { ... }` and `.accessibilityAction(named: "More colors") { ... }`).

`UITests/AccessibilityAuditTests.swift:69-82`: the audit handler prints each issue as a line starting `a11y ` and
ends with `return true`, which tells XCTest to ignore the issue. `testScreensAtALargeTextSize` (`:55-66`) captures
the four panels at one large size and never opens the inline redaction bar.

CI captures from run 47198674368: `Large-text-Backdrop-panel.png` shows the "Linear" and "Colormix" labels of the
segmented control touching the pill edges and the More row cut off; `Backdrop-more.png` shows the third row
clipped at the bottom. The segmented control is `PastelSegmented` (`App/Editor/Toolbar.swift:163`).

Two colors come from outside `Theme` (rule: "Take every color, radius and title font from `App/Design/Theme.swift`"):
`App/Editor/Panels/BackdropPanel.swift:508` uses `Color(.systemGray4)` and `Color(.systemGray6)` for a placeholder.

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

**In scope**: `App/Editor/Toolbar.swift`, `App/Editor/Panels/BackdropPanel.swift`, `App/Design/Theme.swift`, `UITests/AccessibilityAuditTests.swift`.

**Out of scope**: `App/Editor/EditorView.swift` (its two `Color.green` checks stay; W2 owns the file), `App/Editor/RedactControls.swift`, the panel heights in `EditorModel.swift`, the icon and `Mark`.

## Git workflow

- The swarm works on `main` in the shared checkout. Touch only your in-scope files. Take the git lock the manager names (`flock`) around every git command.
- Semantic commits, simple English. Example from this repo: `fix(backdrop): build the swatch row before the scroll reader`.
- Do not push, tag or release unless the manager told you to. Never force-push `main`. No PRs.

## Steps

### Step 1: The tools declare their actions

On the tool image add `.accessibilityAction { model.open(tool) }` and
`.accessibilityAction(named: "How it works") { coach = tool }`, and change the hint to "Opens \(tool.title)".
Check `AutoHideButton` in the same file: if it is a `Button`, leave it; if it is a gesture, give it the same default action.

### Step 2: Large text in the segmented control

In `PastelSegmented` give each segment's label `.lineLimit(1)`, `.minimumScaleFactor(0.75)` and at least 8 points of
horizontal padding. Read `BackdropPanel.swift` around the More row (search `"More"`) and make the panel's content
scroll to its end: the last row must have the same 16 point bottom padding the other panels use (see
`App/Editor/Panels/RedactPanel.swift:47-50` for the pattern).

### Step 3: Placeholder colors from Theme

Replace the two system grays at `BackdropPanel.swift:508` with `Theme.hairline` and `Theme.surface`.

### Step 4: The audit becomes a gate, by evidence

1. Read the last green run's audit lines: `gh run list --workflow ci.yml --branch main --status success -L 1 --json databaseId -q '.[0].databaseId'`, then `gh run view <id> --log | grep "a11y " | sort | uniq -c | sort -rn | head -40`.
2. In the handler, return `false` (fail the test) for the audit types that printed zero lines in that run, and keep `true` (ignore, still printed) for the types that have existing lines. List the ignored types in one comment with the count seen, so the next pass can shrink the list.
3. In `testScreensAtALargeTextSize` add one more launch: draw a box (reuse the drag from `UITests/RedactFlowTests.swift:57` onward) and attach "Large text Box bar".

**Verify**: one CI run green; `ui-screenshots` has "Large text Box bar"; "Large text Backdrop panel" shows both segment labels inside their pills.

## Done criteria

- [ ] `grep -n "accessibilityAction" App/Editor/Toolbar.swift` shows at least two lines
- [ ] `grep -n "systemGray" -r App` prints nothing
- [ ] `grep -n "return false" UITests/AccessibilityAuditTests.swift` matches, or the report says every audit type still has issues (then list them)
- [ ] CI green; only in-scope files changed

## STOP conditions

- The code at the locations in "Current state" does not match the excerpts.
- A verification fails twice after a reasonable fix attempt.
- The fix needs a file outside the in-scope list (another worker owns it). Report the exact change you need.
- The audit log has no `a11y ` lines at all (the audit did not run). Report it; do not turn the gate on blind.
- Making a type fail turns CI red on an issue in a file you do not own. Put that type back on the ignore list and report the element.

## Maintenance notes

- Undo and redo are 42 points wide (`App/Editor/EditorView.swift`, search `width: 42`) against the 44 point rule. W2 can widen them in its cleanup pass.
- Round 2 items Y8 and U3 (large text polish) are narrowed by this plan, not closed.
