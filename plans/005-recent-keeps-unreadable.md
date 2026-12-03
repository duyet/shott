# Plan 005: Recent never deletes an edit it cannot read, and a save reuses the shot Copy already burned in

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- ShottKit/Recents/RecentStore.swift App/Editor/EditorModel.swift Tests/ShottKitTests/RecentStoreTests.swift`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: plan 004 (same file, `RecentStore.swift`; run 004 first)
- **Category**: bug (data loss) + perf
- **Planned at**: commit `69949d2` (main, after round 2 and the Home top card landed), 2026-12-03

## Why this matters

1. **Data loss on any format change (round 1 item X8).** `RecentStore.scan` deletes every folder whose `document.json` does not decode. `Backdrop`, `RecentEdit`, `Fill` and `PixelRect` use synthesized `Codable` with required fields, so the next required field added to any of them, or installing an older App Store build over a newer TestFlight build, makes every saved edit undecodable, and the next listing of Home wipes them all. Round 2 only spared folders that have *no* document yet (a save in flight). A folder that has a document we cannot read is not garbage; it is an edit from another version.
2. **Each Copy burns the redactions twice.** Copy calls `exportPNG()`, which renders through the editor's `RenderCache`, then `saveToRecents()`, whose `RecentStore.save` renders the thumbnail with no cache, so it turns, crops and burns the full-size shot again. On a large capture that is the slow part of Copy's return to Home and of the background save iOS gives only seconds for.

## Current state

Line numbers are from `main` at `69949d2`; plan 004 adds a `sourceSize` field and a `pixelBudget` parameter in this file but does not touch the lines below.

- `ShottKit/Recents/RecentStore.swift:146-165`:
  ```swift
      /// Newest first. A folder whose document or source is unreadable is deleted rather than listed, unless it is a
      /// save still in flight.
      private func scan() -> [RecentEdit] {
          ...
          for folder in folders {
              guard let id = UUID(uuidString: folder.lastPathComponent) else { continue }
              if let stored = readDocument(in: folder), stored.edit.id == id,
                  manager.fileExists(atPath: folder.appending(path: "source.png").path)
              {
                  edits.append(stored.edit)
              } else if !isSaving(folder) {
                  try? manager.removeItem(at: folder)
              }
          }
          ...
      }
  ```
- `:141-144` `readDocument(in:)` returns nil both when `document.json` is missing and when it fails to decode.
- `:167-173` `isSaving(_:)` — true only for a folder with no `document.json` that changed within `abandonedAfter` (600 s).
- `:77-79` in `save`: `for stale in scan().dropFirst(Self.limit) { remove }` — the 60-edit limit applies to listed edits.
- `:64` in `save`: `let rendered = try Renderer.render(doc, maxPixel: Self.thumbnailMaxPixel, photos: photos)` — no `cache:`.
- `ShottKit/Render/RenderCache.swift` — `final class RenderCache: @unchecked Sendable`, safe from any thread; `var burns: Int` counts burn-ins (tests hold budgets against it). Keyed on source, quarters, crop and redactions; a hit is the same picture (`RenderPerfTests` pins this).
- `ShottKit/Render/Renderer.swift:8-10` — `render(_:maxPixel:photos:cache:)` already takes `cache: RenderCache? = nil`.
- `App/Editor/EditorModel.swift` (`:689`) in `writeToRecents()`: `guard let edit = try? await recents.save(document, id: recentID) else { return false }`; the model owns `@ObservationIgnored private let renderCache = RenderCache()` (`:173`).
- Tests: `Tests/ShottKitTests/RecentStoreTests.swift` — `makeStore()` returns `(store, directory)`; round 2 added an `abandonedAfter: 0` store at `:145` for the in-flight case. Model new tests on those.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Lint (needs Docker) | `scripts/swift-format.sh lint` | exit 0 |
| Fix style (needs Docker) | `scripts/swift-format.sh fix` | rewrites files in place |
| Fix style without Docker | after a red lint job: `gh run download <run-id> -n swift-format-patch && git apply swift-format.patch` | patch applies |
| Push the branch for CI | `git push -u origin HEAD:advisor/005-recent-keeps-unreadable` | branch on origin |
| Start CI | `gh workflow run ci.yml --ref advisor/005-recent-keeps-unreadable` | "Created workflow_dispatch event" |
| Find the run id | `sleep 10; gh run list --workflow ci.yml --branch advisor/005-recent-keeps-unreadable -L 1 --json databaseId -q '.[0].databaseId'` | a number |
| Wait for CI | `scripts/ci-watch.sh <run-id>` | exit 0; every job `=success` or `=skipped` |
| Read failures | `gh run view <run-id> --log \| grep -E "recorded an issue\|error: -\[\|: error:" \| head -40` | (only on failure) |

There is no Mac. CI on GitHub Actions (`macos-26`) is the only compiler and test runner. A macOS run often queues for 20 minutes or more; one run per finished change is the norm, not one per step. `scripts/ci-watch.sh` reruns jobs cancelled for lack of a runner (up to 3 times) and exits 0 only when every job passed.

## Scope

**In scope**: `ShottKit/Recents/RecentStore.swift`, `App/Editor/EditorModel.swift` (`writeToRecents` only), `Tests/ShottKitTests/RecentStoreTests.swift`.

**Out of scope**: `Models.swift` (do not add `decodeIfPresent` everywhere; this plan makes a decode failure harmless instead), `RenderCache` size limits, Home UI for unreadable edits (they are simply not listed).

## Git workflow

- Branch: `advisor/005-recent-keeps-unreadable`.
- Commits: semantic, matching `git log` (for example `fix(recent): keep an edit this version cannot read instead of deleting it`). Simple English, no "comprehensive". release-please builds the changelog from `feat` and `fix`. End each commit message with the attribution lines your operator requires.
- Push only this branch, to run CI. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: CI green on the branch, `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.

## Steps

### Step 0: Branch from current main

```bash
git fetch origin
git switch -c advisor/005-recent-keeps-unreadable origin/main
```

**Verify**: `git log -1 --format=%s` prints the latest main commit subject, and the drift check above printed nothing.

### Step 1: Delete only what is truly broken

Rewrite the loop body in `scan()` so that, for a folder named by a UUID:
- document decodes, ids match, `source.png` exists → list it (as now);
- `document.json` exists but does not decode, or its id does not match → **skip it, do not delete** (an edit from another version);
- `document.json` exists and decodes but `source.png` is missing → delete (nothing can ever show it);
- no `document.json` → delete unless `isSaving(folder)` (as now).

Split `readDocument` or check `FileManager.default.fileExists` for `document.json` so the two nil cases are told apart. Update the doc comment of `scan()` to say which folders are deleted and why an unreadable document is kept.

**Verify**: `grep -n "removeItem" ShottKit/Recents/RecentStore.swift` — read each match and confirm none runs for a folder whose `document.json` exists but fails to decode.

### Step 2: Pass the editor's render cache to the thumbnail render

Add `cache: RenderCache? = nil` to `RecentStore.save` and pass it to `Renderer.render(doc, maxPixel: Self.thumbnailMaxPixel, photos: photos, cache: cache)`. In `EditorModel.writeToRecents()`, pass `cache: renderCache`.

**Verify**: `grep -n "cache: renderCache" App/Editor/EditorModel.swift` → includes the `recents.save` call.

### Step 3: Tests, then CI

**Verify**: `scripts/ci-watch.sh <run-id>` exits 0; new tests pass.

## Test plan

In `RecentStoreTests.swift`:
1. `anEditThisVersionCannotReadIsKeptNotDeleted` — save an edit, overwrite its `document.json` with `{"edit":{"future":true}}`, call `list()`: it is not listed, and the folder and its `source.png` still exist.
2. `aDocumentWithoutItsScreenshotIsRemoved` — save, delete `source.png`, `list()` → not listed and the folder is gone.
3. `aSaveReusesTheBurnedInShot` — `let cache = RenderCache()`; `let doc = edited()`; `let saved = try await store.save(doc, id: nil, cache: cache)`; `#expect(cache.burns == 1, "The save burned through the cache")` (without Step 2 it stays 0); then `_ = try Renderer.render(doc, cache: cache)` and `try await store.save(doc, id: saved.id, cache: cache)`; `#expect(cache.burns == 1, "Export and a second save reuse the same burn")`.

## Done criteria

- [ ] `scripts/ci-watch.sh <run-id>` exits 0; 3 new tests pass; existing `RecentStoreTests` (including round 2's in-flight test) pass
- [ ] `git diff --name-only origin/main` lists only in-scope files
- [ ] `plans/README.md` row 005 updated

## STOP conditions

- An excerpt does not match the live code (drift).
- Plan 004 has not landed (`grep -n "sourceSize" ShottKit/Recents/RecentStore.swift` is empty): STOP, run 004 first.
- An existing test expects an undecodable folder to be deleted: report it rather than changing the test's intent.

## Maintenance notes

- Kept-but-unreadable folders do not count toward the 60-edit limit and are never cleaned up automatically. Settings' "Clear recent edits" (round 2, `deleteAll()`) still removes them. If this ever matters, add a cleanup for unreadable folders older than, say, 90 days.
- Adding a required field to a stored type is still a bug (the edit disappears from Home), just no longer a deletion. Prefer `decodeIfPresent` with a default, as `Redaction` and `DocumentState` already do.
