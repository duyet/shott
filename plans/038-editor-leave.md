# Plan 038: Leaving, sharing, and reopening an edit does not drop it

> **Executor instructions**: Follow this plan step by step. Work only in `/home/duyet/project/shott-038`. Do not edit `/home/duyet/project/shott` (it has uncommitted work; this worktree already has that diff applied, unstaged). Do not push or merge.
>
> **Drift check**: `git diff --stat 92d7714 -- App/Editor/EditorModel.swift App/Editor/EditorView.swift App/Home/HomeView.swift App/Intents/IncomingImageInbox.swift ShottKit/Document/Models.swift`
> The worktree should already show the uncommitted Recent-keep diff against `92d7714`. If that diff is missing, stop. Do not re-apply it from the main checkout.

## Status

- **Priority**: P1
- **Effort**: L
- **Risk**: MED
- **Depends on**: the uncommitted Recent-keep diff already applied in this worktree
- **Category**: correctness
- **Planned at**: commit `92d7714` plus that diff, 2026-12-20

## Why this matters

The Recent-keep diff waits for a private-detail scan before Back returns, and it writes Recent before Copy and Save render. These holes are still open on top of that diff:

1. `HomeView.closeEditor` (around line 353) always sets `opened = nil` after `reloadRecents()`. Back and Copy call that from a task that can still be in flight when a shortcut opens another edit (`openFromShortcut`, around line 107). The late close clears the new editor. Its image is only in memory.
2. `openFromShortcut` ignores `keepEdits()` returning false. `switched(to:)` (around line 2469) does too. Back already stays and says the edit was not kept (`EditorView.close`, around line 599).
3. `keepEdits` (around line 2434) calls `finishEditingText()` and, when `canUndo` is false, settles and returns true without saving. A coalesced draft (`applyCoalesced`, 600 ms, used by the custom solid color) is not a step until `endGesture()`. `keepEditsBeforeSuspension` (around line 2443) also returns when `canUndo`, `isPlacing`, and `hasPendingScans` are all false, so an open draft is ignored. When iOS calls the expiring block with `expired == true`, the save task is not cancelled.
4. Share still builds a `ShotPNG` (`EditorView` around line 574, `Export.swift`) that renders with no `saveToRecents()`. In the extension that render can jetsam the process.
5. While `model.lift != nil`, `renderRequest` (around line 2485) drops the held mark from `preview`. `sharePreview` (around line 589) hands that bitmap to the share sheet. Share is disabled for a scan or a placement, not for a lift. Copy, Save, and the shared file still render the settled document.
6. `readWords()` runs once on open. `addImages` skips it when auto-hide is off. `replaceImage` only auto-hides. `duplicateImage` never scans. `ShotImage.duplicated()` (`Models.swift` around line 557) copies mark ids onto the new image.
7. `IncomingImageInbox.pending` is one slot. `deliver` overwrites it. Home watches `pending != nil`, so a second deliver while one is pending does not fire `onChange`.
8. `DocumentState` does not encode `activeImageID`. Every load activates `images[0]`.

## Out of scope

- Do not change hit testing (`StrokeGeometry.touches` vs the Catmull-Rom path). That is plan 039.
- Do not open multi-image Recents in the share extension.
- Do not add a QR pass with no nearby words.
- Do not change the 50 MB auto-hide cutoff.
- An untouched screenshot (no undo after the draft is committed, no scan, not placing) still saves nothing.

## Steps

Commit the already-applied Recent-keep diff first, as `fix(editor): keep a shortcut edit in Recent`, then the steps below as one or more `fix(editor):` commits. Do not commit plan files.

### Step 1: Close only the edit that asked to close

`closeEditor` remembers `opened?.id` before the reload. It sets `opened = nil` only when that id is still the open one. Copy's delayed `finish()` uses the same `onClose`, so this covers both.

### Step 2: A failed keep does not switch away

If `keepEdits()` is false, `openFromShortcut` does not call `open`. Show the same idea as Back: the current edit could not be kept. `switched(to:)` returns without building the next model when the keep fails, and the Recent chip shows that notice instead of doing nothing. A missing Recent (load throws) stays the quiet nil it is today. Do not drop the current editor on a failed keep.

### Step 3: Commit a draft before deciding there is nothing to save

At the start of `keepEdits()` and `keepEditsBeforeSuspension()`, after `finishEditingText()`, call `endGesture()` so a coalesced color or an open drag is a step before the `canUndo` check. Still return true without writing when there is then no undo, no placement, and no pending scan.

On `expired == true`, cancel the save task and return. Do not delete a folder. `document.json` stays last, as `RecentStore.save` already writes it. Cancelling cannot roll back a write that already finished.

### Step 4: Share writes Recent before the full-size render

The Share transfer awaits `saveToRecents()` before `pngData`. If the keep returns false, do not render; surface the couldn't-keep notice and do not call `onExport`. If the render throws, the Recent from the successful keep stays (same as Copy) and the failure toast still shows. Exports still call `endGesture` / settle inside the existing save and `exportPNG` paths. Do not export a thrown render.

### Step 5: The share sheet preview is not the lifted bitmap

While `model.lift != nil`, do not pass `model.preview` to `SharePreview` (use the same photo placeholder as a nil preview) and disable Share, along with the existing scan and placement disables. Copy, Save, and `ShotPNG`'s file are unchanged by this step. Typing a note lifts it too; Share stays disabled until that lift is gone.

### Step 6: Words on a screenshot added after open

After add, replace, and duplicate, run the existing words pass for any new id that has no `foundWords` yet. When auto-hide is on, a duplicate also gets `hidePrivateDetails` for that id (add and replace already do). Give the duplicate new ids for its redactions, strokes, arrows, notes, and `markOrder`, so it does not share mark ids with the original. Pixels stay shared (`duplicated()` already shares `source`).

### Step 7: Queue shortcut images

`deliver` appends. `take()` removes one. Home opens from the queue count, not from a Bool. A second image delivered while the first is pending is opened after the first, and each open still keeps the current edit first. If the keep fails, stop and leave the remaining images queued.

### Step 8: Remember the active screenshot

Add `activeImageID` to `DocumentState`, `decodeIfPresent`, missing means the first image (today's behavior, including a legacy one-screenshot file). On load, activate that id when it is still in `images`. Do not change golden pixel renders. If a round-trip test compares encoded JSON, update it only for this key.

### Step 9: Tests

Extend `Tests/ShottKitTests/EditorModelTests.swift`. The suite host is the app, so `HomeModel` and `IncomingImageInbox` are in reach. Add focused tests:

- `keepEdits()` after `applyCoalesced` and before the 600 ms commit writes the color (or at least leaves `canUndo` true and a Recent).
- `keepEdits()` with no edit, no draft, no scan still writes nothing.
- A duplicate's mark ids differ from the original, and a word pass is requested for the new id when you can do that without Vision (if Vision is unavailable in the unit host, assert the id rewrite and that `foundWords` is not copied onto the old ids only; do not fake a successful OCR).
- `DocumentState` round-trip keeps `activeImageID`, and a payload without the key still decodes to the first image.
- Inbox `deliver` twice then `take` once returns the first image and leaves the second.

Do not weaken `leavingWhilePrivateDetailsAreBeingReadKeepsThem` or `savingTellsTheAppARecentChanged`.

There is no Mac here. `swift-format` is the local check:

```bash
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD:/src" -w /src swift:6.3 swift format lint --strict <files you changed>
```

Expected: exit 0. Then `bash scripts/check-rules.sh` if it does not need Xcode. Do not start CI yourself; the reviewer will.

## Done criteria

- [ ] A late `closeEditor` does not clear a newer `opened` id
- [ ] `keepEdits() == false` does not open a shortcut image or swap Recent
- [ ] An open draft is committed before the empty-keep return
- [ ] An expired background activity cancels the save task
- [ ] Share saves before `pngData` and does not render when the keep fails
- [ ] Share's preview ignores `model.preview` while `lift != nil`
- [ ] A duplicate does not share mark ids, and new images get a words pass
- [ ] Two delivers do not drop the first image
- [ ] A reopened edit restores `activeImageID` when present
- [ ] `swift format lint --strict` exits 0 on the edited Swift
- [ ] The main checkout was not modified

## STOP conditions

- The Recent-keep diff is not in the worktree.
- A test only passes if you always save, including an untouched screenshot.
- `endGesture()` during an in-flight scan drops the scan. Stop and report.
- Golden pixel bytes change. Stop. Do not update goldens.

## Worktree

`/home/duyet/project/shott-038`, branch `plan/038-editor-leave`, from `92d7714`, with the main checkout's unstaged diff already applied.
