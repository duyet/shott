# Plan 019: Clear removes picked photos too, the privacy manifest declares the file timestamp read, and the opt-out holds in the share extension

> **Executor instructions**: Follow this plan step by step. Run every verification and confirm the expected
> result before the next step. If anything in "STOP conditions" occurs, stop and report. Do not improvise.
> The swarm manager maintains `plans/README.md`; report your result to the manager.
>
> **Drift check (run first)**: `git diff --stat bc7bbed..HEAD -- App/Home App/Settings App/Analytics App/ShottApp.swift App/Resources/PrivacyInfo.xcprivacy ShottAction Tests/ShottKitTests/AnalyticsTests.swift`
> If an in-scope file changed since this plan was written, compare the "Current state" excerpts with the live
> code first. A mismatch is a STOP condition.

## Status

- **Priority**: P1
- **Effort**: M
- **Risk**: LOW
- **Depends on**: plans/018-render-memory-and-photo-store.md step 4 (for step 2 only)
- **Category**: security
- **Planned at**: commit `bc7bbed`, 2026-12-04
- **Worker**: W4 (shell)

## Why this matters

Shott is a privacy tool, so its own shell must be exact. Four gaps: the privacy manifests do not declare a
required-reason API the code uses (App Store Connect warns on this and can reject); "Clear recent edits" leaves
up to six photos the user picked as backdrops on disk with no way to delete them; a user who turns analytics off
in the app can still be counted by a share extension process that read the answer earlier; and one sheet breaks
the "every sheet sets `presentationBackground(Theme.page)`" rule.

## Current state

**A. Manifest.** `ShottKit/Recents/RecentStore.swift:259` reads a file timestamp:

```swift
let changed = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
```

`App/Resources/PrivacyInfo.xcprivacy` and `ShottAction/PrivacyInfo.xcprivacy` are identical, and their
`NSPrivacyAccessedAPITypes` array has one entry, `NSPrivacyAccessedAPICategoryUserDefaults` with reasons `CA92.1`
and `1C8F.1`. `RecentStore` is compiled into both targets (`project.yml` lists `ShottKit` for both).

**B. Clear.** `App/Settings/SettingsView.swift:114-124`:

```swift
.alert("Clear Recent Edits?", isPresented: $isClearingRecents) {
    Button("Clear", role: .destructive) {
        Task {
            // The row says cleared only when it is true.
            if (try? await RecentStore.shared.deleteAll()) != nil { clearedCount += 1 }
        }
    }
    Button("Cancel", role: .cancel) {}
} message: {
    Text("This removes every recent edit and the screenshot it keeps. It can't be undone.")
}
```

The footer at `:88-91` says "They stay on this iPhone, out of backups, until you clear them." Picked photos live in
`PhotoBackdropStore.shared` (App Group folder `Backdrops`). The remembered backdrop is stored under
`EditorModel.lastBackdropKey` in `SharedContainer.defaults`; `EditorModel.defaultPhotoIDs(in:)`
(`App/Editor/EditorModel.swift:350`) returns the photo ids it names.

**C. Opt-out.** `App/Analytics/Analytics.swift:241-243` reads the answer once, in `init`:

```swift
let answer = defaults.object(forKey: Self.optOutKey) as? Bool
self.hasAnswered = answer != nil
self.isEnabled = answer ?? false
```

iOS can keep an extension process alive between uses, and the app and the extension share the defaults. Also in
this file: `flush` (about `:286-296`) empties the queue before the send, so a failed send drops the batch.

**D. Sheet.** `App/Home/HomeView.swift:206-209`:

```swift
.sheet(item: $model.sharedFile) { file in
    ShareSheet(url: file.url)
        .presentationDetents([.medium, .large])
}
```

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
- `App/Resources/PrivacyInfo.xcprivacy`, `ShottAction/PrivacyInfo.xcprivacy`
- `App/Settings/SettingsView.swift`, `App/Home/HomeView.swift`
- `App/Analytics/Analytics.swift`, `App/ShottApp.swift`, `ShottAction/ActionViewController.swift`, `ShottAction/ActionRootView.swift`
- `Tests/ShottKitTests/AnalyticsTests.swift`, `UITests/HomeTests.swift`

**Out of scope**: `ShottKit/` (W3), `App/Editor/` (W1, W2, W6), `docs/` and `site/` (W5 fixes the analytics table), the analytics key in `Analytics.swift` (a public write-only key by design; never copy its value anywhere).

## Git workflow

- The swarm works on `main` in the shared checkout. Touch only your in-scope files. Take the git lock the manager names (`flock`) around every git command.
- Semantic commits, simple English. Example from this repo: `fix(backdrop): build the swatch row before the scroll reader`.
- Do not push, tag or release unless the manager told you to. Never force-push `main`. No PRs.

## Steps

### Step 1: Declare the file timestamp read

In both manifests add a second dict to `NSPrivacyAccessedAPITypes`:

```xml
<dict>
	<key>NSPrivacyAccessedAPIType</key>
	<string>NSPrivacyAccessedAPICategoryFileTimestamp</string>
	<key>NSPrivacyAccessedAPITypeReasons</key>
	<array>
		<string>C617.1</string>
	</array>
</dict>
```

C617.1 is the reason for timestamps of files inside the app or App Group container. Keep the files identical.

**Verify**: `diff App/Resources/PrivacyInfo.xcprivacy ShottAction/PrivacyInfo.xcprivacy` prints nothing, and `python3 -c "import plistlib,sys;plistlib.load(open('App/Resources/PrivacyInfo.xcprivacy','rb'))"` exits 0.

### Step 2: Clear also removes picked photos (needs plan 018 step 4 on main)

In the alert's Clear button, after `deleteAll()` succeeds: `try? PhotoBackdropStore.shared.removeAll()` in a
detached task, and when `!EditorModel.defaultPhotoIDs(in: SharedContainer.defaults).isEmpty` remove
`EditorModel.lastBackdropKey` from `SharedContainer.defaults`, so the next screenshot does not open on a photo that
is gone. Change the alert message to "This removes every recent edit, the screenshot it keeps and the photos you
picked as backdrops. It can't be undone." and the footer's last sentence to "They and the photos you pick as
backdrops stay on this iPhone, out of backups, until you clear them."

**Verify**: `grep -n "removeAll" App/Settings/SettingsView.swift` matches.

### Step 3: The opt-out is read when it matters

In `Analytics` add `func reloadAnswer()` that re-reads `optOutKey` into `hasAnswered` and `isEnabled`, and drops the
queued events when the answer is now off. Call it at the top of `track` only in the extension
(`SharedContainer.isExtension`), and from `App/ShottApp.swift` when the scene becomes active (read the file; it
already watches the scene phase for the flush). In `flush`, put the batch back at the front of the queue when the
send fails, and keep at most 200 queued events (drop the oldest).

Tests in `AnalyticsTests.swift` (it already injects `defaults` and a `sender`): the answer set to off in defaults
after `init` plus `reloadAnswer()` means `track` sends nothing; a failing sender followed by a working one delivers
the first batch once.

### Step 4: The share sheet follows the sheet rule

Add `.presentationBackground(Theme.page)` after `.presentationDetents([.medium, .large])` at `HomeView.swift:208`.

### Step 5: Cleanup in your files (from plan 023)

- `ShottAction/ActionRootView.swift:7-14`: `ActionRootView` only wraps `EditorView(source:onClose:)`. Use `EditorView` directly at its one caller (`ShottAction/ActionViewController.swift:29`), delete the struct, move its doc comment to the call site if it still says something the code does not, and remove `import UIKit` from `ActionRootView.swift` if nothing else in the file needs it.
- The two ink capsule buttons in `ActionRootView.swift` are 40 points high (`.frame(minHeight: 40)`); make them `Theme.target`.

**Verify (all steps)**: one CI run green; `scripts/check-rules.sh` prints `rules ok`.

## Test plan

Two analytics unit tests (step 3). Existing `UITests/HomeTests.swift` and `ShareExtensionTests.swift` stay green.

## Done criteria

- [ ] `grep -c "NSPrivacyAccessedAPICategoryFileTimestamp" App/Resources/PrivacyInfo.xcprivacy ShottAction/PrivacyInfo.xcprivacy` prints 1 for each
- [ ] `grep -n "presentationBackground" App/Home/HomeView.swift` includes the share sheet
- [ ] `grep -rn "ActionRootView" ShottAction App` returns nothing
- [ ] CI green; only in-scope files changed

## STOP conditions

- The code at the locations in "Current state" does not match the excerpts.
- A verification fails twice after a reasonable fix attempt.
- The fix needs a file outside the in-scope list (another worker owns it). Report the exact change you need.
- `PhotoBackdropStore.removeAll` is not on `main` yet. Do every other step and report step 2 as waiting.
- `Analytics` is not shaped as section C says (for example the answer is already re-read).

## Maintenance notes

- The store listing and the privacy page say what Clear does; W5 updates `site/` and `docs/launch/app-store.md` in plan 021.
- Not planned: a stricter file protection class for `source.png` (owner decision; it can break saves while the phone is locked).
