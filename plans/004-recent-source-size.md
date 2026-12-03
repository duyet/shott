# Plan 004: A Recent reopens with its boxes on the right pixels at any decode size, and every import path honors the pixel budget

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- ShottKit/Recents/RecentStore.swift ShottKit/Import/ImageLoader.swift App/Intents/EditInShottIntent.swift App/Editor/EditorModel.swift Tests/ShottKitTests/RecentStoreTests.swift Tests/ShottKitTests/ImageLoaderTests.swift`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P1
- **Effort**: M
- **Risk**: MED (touches how saved edits load; a mistake misplaces boxes)
- **Depends on**: plans 002 and 003 (they edit `App/Editor/EditorModel.swift`; run them first)
- **Category**: bug (privacy, crash)
- **Planned at**: commit `69949d2` (main, after round 2 and the Home top card landed), 2026-12-03

## Why this matters

A Recent edit stores its crop, boxes and word boxes as absolute pixels of the decoded screenshot, but not the size of that screenshot. `RecentStore.load` decodes `source.png` through `ImageLoader`, whose pixel budget can shrink the image:

- **Old Recents.** Up to v0.1.11 the app decoded at full size (`git show v0.1.11:ShottKit/Import/ImageLoader.swift`: `kCGImageSourceThumbnailMaxPixelSize: min(longest, maxPixel ?? longest)`). v0.1.12 added the 36 MP budget (`maxPixelCount`). A Recent made from a 48 MP photo before that now reopens at about 36 MP with every box about 13% off its target. Home's Share renders that Recent with no preview, so the user never sees that the detail is no longer hidden.
- **The share extension.** Round 2 caps images shared to "Edit in Shott" at 6 MP (`ImageLoader.extensionPixelCount`) because iOS ends extensions at about 120 MB. But the extension's stack button opens other Recents through `RecentStore.load` with the 36 MP default, so picking a Recent made from a large photo can still crash the extension. Simply passing the 6 MP budget would misplace every box, which is the first bug.
- **Other import gaps.** When a share provider offers only a `UIImage`, `ImageLoader` ignores the budget entirely. `ImageLoader.load(from:)` also gives up at the first representation that fails to decode instead of trying the next one. The Shortcuts intent decodes up to 36 MP on the main thread.

After this plan each saved edit records its source size, loading scales the edit's geometry to whatever size was decoded (rounding boxes outward, so they never shrink), the extension loads Recents at its own budget, and every import path stays inside the budget.

## Current state

Line numbers are from `main` at `69949d2`.

- `ShottKit/Recents/RecentStore.swift` — `actor RecentStore`, one folder per edit (`source.png`, `document.json`, `thumb.jpg`).
  - `:27-30`:
    ```swift
        private struct StoredDocument: Codable {
            var edit: RecentEdit
            var state: DocumentState
        }
    ```
  - `:57-60` in `save`: `source.png` is written once, from `doc.source.cgImage`, only when it does not exist yet.
  - `:74` `let encoded = try JSONEncoder().encode(StoredDocument(edit: edit, state: doc.state))`
  - `:89-99`:
    ```swift
        func load(_ id: UUID, keeping: Set<String> = []) async throws -> ShotDocument {
            let folder = folder(for: id)
            let data = try Data(contentsOf: folder.appending(path: "document.json"))
            let stored = try JSONDecoder().decode(StoredDocument.self, from: data)
            let source = try ImageLoader.decode(contentsOf: folder.appending(path: "source.png"))
            ...
            return ShotDocument(source: SourceImage(source), state: stored.state)
        }
    ```
- `ShottKit/Document/Models.swift` — `DocumentState` (`crop: PixelRect`, `backdrop: Backdrop?`, `redactions: [Redaction]`, `quarters: Int`). Crop and redactions are in the *turned* frame (`quarters` clockwise quarter turns of the source). `Redaction.target` is `.area` or `.text(boxes: [PixelRect])`. `Orientation.size(_:quarters:)` in `ShottKit/Render/Orientation.swift` gives the turned size. Do not change `Models.swift`: the new field belongs to `RecentStore`'s private `StoredDocument`.
- `ShottKit/Import/ImageLoader.swift`:
  - `:54` `static let maxPixelCount = 36_000_000`; `:59` `static let extensionPixelCount = 6_000_000`; `:62` `static func longSide(width:height:maxPixel:pixelBudget:) -> Int`.
  - `:74-83` `load(from providers:)` loops providers with `try await`, so the first throw ends the loop.
  - `:86-127` `load(from provider:)` picks only the *first* registered type that conforms to `.image`, then a file URL, then `UIImage` (`:113`).
  - `:129-136`:
    ```swift
        private static func upright(_ image: UIImage) -> CGImage? {
            if image.imageOrientation == .up, let cgImage = image.cgImage { return cgImage }
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = image.scale
            return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
                image.draw(at: .zero)
            }.cgImage
        }
    ```
    No budget, and `.default()` may pick an extended-range (16-bit) format.
- `App/Intents/EditInShottIntent.swift:15-20`:
  ```swift
      @MainActor
      func perform() async throws -> some IntentResult {
          let decoded = try ImageLoader.decode(image.data)
          IncomingImageInbox.shared.deliver(decoded)
          return .result()
      }
  ```
- `App/Editor/EditorModel.swift` (`:733-738`) `switched(to:)` calls `recents.load(id, keeping: keeping)`. This is how the stack button opens another Recent, in the app and in the extension.
- `ShottKit/Shared/SharedContainer.swift:25` `static let isExtension` — true inside the share extension.
- Tests: `Tests/ShottKitTests/RecentStoreTests.swift` (`makeStore()` gives a temp-dir store; `edited()` builds a 100x200 document with a crop, an area box and a text box). `Tests/ShottKitTests/ImageLoaderTests.swift` (`pngData(width:height:)`, `provider(for:)` build fixtures in code). Copy their style.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Lint (needs Docker) | `scripts/swift-format.sh lint` | exit 0 |
| Fix style (needs Docker) | `scripts/swift-format.sh fix` | rewrites files in place |
| Fix style without Docker | after a red lint job: `gh run download <run-id> -n swift-format-patch && git apply swift-format.patch` | patch applies |
| Push the branch for CI | `git push -u origin HEAD:advisor/004-recent-source-size` | branch on origin |
| Start CI | `gh workflow run ci.yml --ref advisor/004-recent-source-size` | "Created workflow_dispatch event" |
| Find the run id | `sleep 10; gh run list --workflow ci.yml --branch advisor/004-recent-source-size -L 1 --json databaseId -q '.[0].databaseId'` | a number |
| Wait for CI | `scripts/ci-watch.sh <run-id>` | exit 0; every job `=success` or `=skipped` |
| Read failures | `gh run view <run-id> --log \| grep -E "recorded an issue\|error: -\[\|: error:" \| head -40` | (only on failure) |

There is no Mac. CI on GitHub Actions (`macos-26`) is the only compiler and test runner. A macOS run often queues for 20 minutes or more; one run per finished change is the norm, not one per step. `scripts/ci-watch.sh` reruns jobs cancelled for lack of a runner (up to 3 times) and exits 0 only when every job passed.

## Scope

**In scope**:
- `ShottKit/Recents/RecentStore.swift`
- `ShottKit/Import/ImageLoader.swift`
- `App/Intents/EditInShottIntent.swift`
- `App/Editor/EditorModel.swift` (`switched(to:)` only)
- `Tests/ShottKitTests/RecentStoreTests.swift`, `Tests/ShottKitTests/ImageLoaderTests.swift`

**Out of scope**:
- `ShottKit/Document/Models.swift` (no new field on `DocumentState`).
- Changing `maxPixelCount` or `extensionPixelCount`.
- `RecentStore.scan` deletion rules (plan 005).
- `App/Home/*` (Home is being changed on another branch).

## Git workflow

- Branch: `advisor/004-recent-source-size`.
- Commits: semantic, matching `git log` (for example `fix(recent): keep boxes on the right pixels when a Recent is decoded smaller`). Simple English, no "comprehensive". release-please builds the changelog from `feat` and `fix`. End each commit message with the attribution lines your operator requires.
- Push only this branch, to run CI. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: CI green on the branch, `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.

## Steps

### Step 0: Branch from current main

```bash
git fetch origin
git switch -c advisor/004-recent-source-size origin/main
```

**Verify**: `git log -1 --format=%s` prints the latest main commit subject, and the drift check above printed nothing.

### Step 1: Record the source size with each saved edit

Add `var sourceSize: PixelSize?` to `StoredDocument` (optional, so documents written before this change still decode; synthesized `Codable` uses `decodeIfPresent` for optionals). In `save`, write `sourceSize: doc.source.pixelSize`. Comment: the edit's crop and boxes are pixels of a source this size.

**Verify**: `grep -n "sourceSize" ShottKit/Recents/RecentStore.swift` → at least 3 matches (field, save, load).

### Step 2: Scale the geometry to the decoded size on load

Add an internal static helper in `RecentStore` (internal so tests can call it):

```swift
/// The edit's geometry for a source decoded at `decoded` pixels when it was made on one of `saved` pixels. Boxes
/// and word boxes grow outward when rounded, so a box never hides less than it did.
static func scaled(_ state: DocumentState, from saved: PixelSize, to decoded: PixelSize) -> DocumentState
```

Rules:
- If `saved == decoded`, return `state` unchanged.
- Work in the turned frame: `let a = Orientation.size(saved, quarters: state.quarters)`, `let b = Orientation.size(decoded, quarters: state.quarters)`; `sx = Double(b.width) / Double(a.width)`, `sy = Double(b.height) / Double(a.height)`.
- Redaction `rect` and every `.text` word box: `x0 = floor(x * sx)`, `y0 = floor(y * sy)`, `x1 = ceil((x + width) * sx)`, `y1 = ceil((y + height) * sy)`.
- `crop`: round each edge to nearest, then clamp inside `PixelRect(b)`; keep width and height at least 1.
- `backdrop` and `quarters` unchanged.

In `load`: after decoding, compute `saved = stored.sourceSize ?? <size from the PNG header of source.png>`. Read the header without decoding pixels: `CGImageSourceCreateWithURL` + `CGImageSourceCopyPropertiesAtIndex` → `kCGImagePropertyPixelWidth/Height`; every edit saved so far has its state in that frame, because `source.png` was written from `doc.source`. If neither is available, throw `ImageLoadError.undecodable` (never guess). Then build the document from `RecentStore.scaled(stored.state, from: saved, to: PixelSize(width: source.width, height: source.height))`.

**Verify**: `grep -n "static func scaled" ShottKit/Recents/RecentStore.swift` → 1 match.

### Step 3: Let the caller choose the decode budget, and use the extension's in the extension

Add `pixelBudget: Int = ImageLoader.maxPixelCount` to `RecentStore.load` and pass it to `ImageLoader.decode(contentsOf:pixelBudget:)`. In `EditorModel.switched(to:)`, pass `pixelBudget: SharedContainer.isExtension ? ImageLoader.extensionPixelCount : ImageLoader.maxPixelCount`.

Saving afterwards is consistent without more changes: the edit is saved with `sourceSize` = the smaller decoded size, `source.png` is not rewritten, and the next full-size load scales the geometry back up.

**Verify**: `grep -n "extensionPixelCount" App/Editor/EditorModel.swift` → 1 match.

### Step 4: Every import path honors the budget and tries every representation

In `ImageLoader`:
1. `load(from providers:)`: catch errors per provider and go on to the next; if every provider fails, throw `ImageLoadError.noImage`.
2. `load(from provider:)`: try each registered type identifier that conforms to `.image`, in order, then the file URL, then `UIImage`; an attempt that throws moves on to the next. Return nil when all fail.
3. `upright(_:)` → take `maxPixel` and `pixelBudget`. Compute the pixel size (`image.size` × `image.scale`) and the target long side with `longSide(width:height:maxPixel:pixelBudget:)`. If the image is `.up`, has a `cgImage`, and fits, return it. Otherwise draw it with `UIGraphicsImageRenderer` at the scaled size, using a format with `scale = 1` and `preferredRange = .standard`.

**Verify**: `grep -n "preferredRange = .standard" ShottKit/Import/ImageLoader.swift` → 1 match.

### Step 5: Decode the Shortcuts image off the main thread

In `EditInShottIntent.perform()`: copy `image.data` into a local, decode it in `Task.detached(priority: .userInitiated) { try ImageLoader.decode(data) }.value`, then call `IncomingImageInbox.shared.deliver` on the main actor as now.

**Verify**: `grep -n "Task.detached" App/Intents/EditInShottIntent.swift` → 1 match.

### Step 6: Tests, then CI

**Verify**: `scripts/ci-watch.sh <run-id>` exits 0 and the new tests appear as passed in the log.

## Test plan

In `RecentStoreTests.swift` (use `makeStore()` and `edited()`):
1. `aRecentDecodedSmallerKeepsItsBoxesOnTheSamePixels` — save `edited()` (100x200 source), `load(id, pixelBudget: 5_000)` (decodes at about 50x100). Expect the source to be smaller, and every redaction rect and word box to equal the original scaled by the decoded/saved ratio with outward rounding (compute the expectation with the same formula in the test, and also assert each scaled rect, divided back, still contains the original).
2. `anOldSaveWithoutASourceSizeUsesThePNGSize` — save, then rewrite `document.json` without the `sourceSize` key (decode it as `[String: Any]` with `JSONSerialization`, remove the key, write it back); load with a small budget; expect the same scaled boxes as test 1.
3. `scaledKeepsATurnedEditInItsFrame` — call `RecentStore.scaled` directly on a state with `quarters: 1` and a non-square size, and check x scales with the turned width.

In `ImageLoaderTests.swift`:
4. `aUIImageOnlyProviderStaysInTheBudget` — an `NSItemProvider(object: UIImage(cgImage: <4000x3000 image>))`; `ImageLoader.load(from: [provider], pixelBudget: 1_000_000)`; expect `width * height <= 1_000_000`.
5. `aBrokenFirstRepresentationFallsBackToTheNext` — one provider with two registered representations: first `UTType.png` returning garbage bytes, then `UTType.jpeg` returning a real JPEG (or PNG bytes registered as `.tiff`); expect a decoded image, not a throw.

## Done criteria

- [ ] `scripts/ci-watch.sh <run-id>` exits 0; the 5 new tests pass; existing `RecentStoreTests` and `ImageLoaderTests` pass unchanged
- [ ] `grep -n "sourceSize" ShottKit/Recents/RecentStore.swift` → field, save and load
- [ ] `git diff --name-only origin/main` lists only in-scope files
- [ ] `plans/README.md` row 004 updated

## STOP conditions

- An excerpt does not match the live code (drift).
- An existing `RecentStoreTests` round-trip test fails after Step 2 (scaling must be the identity at equal sizes).
- `RecentStore.load` turns out to be called from a place not listed here that needs a different budget (`grep -rn "\.load(" App ShottAction`): report the call site.
- You find a way the state could be in a frame other than `source.png`'s for an old save.

## Maintenance notes

- Any future change to decode sizes is now safe for Recents, as long as `save` keeps writing `sourceSize` from `doc.source`.
- If `source.png` is ever rewritten on save (for example to store the smaller extension copy), the stored `sourceSize` must change with it in the same save.
- Reviewers: check the outward rounding (floor for the min edge, ceil for the max edge) and that the crop is clamped.
