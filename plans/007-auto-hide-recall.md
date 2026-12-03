# Plan 007: Auto-hide catches short passwords and bearer tokens, and text boxes read non-English text

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. When done, update the status row for this plan
> in `plans/README.md` — unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git fetch origin && git diff --stat 69949d2 origin/main -- ShottKit/Recognize/SensitiveText.swift ShottKit/Recognize/TextFinder.swift Tests/ShottKitTests/SensitiveTextTests.swift Tests/ShottKitTests/OCRTests.swift`
> Expected: no output. If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P2
- **Effort**: M
- **Risk**: MED (more matches can mean false positives; a second OCR language pass can be slower)
- **Depends on**: none
- **Category**: bug (privacy)
- **Planned at**: commit `69949d2` (main, after round 2 and the Home top card landed), 2026-12-03

## Why this matters

Auto-hide is the feature the App Store listing leads with: a new screenshot opens with its private details hidden. Two gaps let a detail stay visible while the app says nothing (or says "No private details found"):

1. **Short secrets with a name.** A value assigned to a password is only matched at 8 characters or more (`assigned` pattern), and named codes only when they are 4-8 *digits* (`code` pattern). "Password: hunter2" and "PIN: ab12" are not hidden. Bearer tokens in an `Authorization: Bearer ...` header are only caught when they happen to mix upper case, lower case and 3 digits.
2. **English-only reading.** `TextFinder.textRequest` sets no recognition language, so Vision reads en-US only. A text box drawn over a line of Japanese, Chinese, Korean or other non-Latin text with some Latin or digits in it finds only the Latin words, shrinks its outline to them (`Redactor.outline`), and leaves the rest visible. Auto-hide's scan uses the same request.

After this plan both patterns are covered with tests, and Vision detects the language of what it reads.

## Current state

- `ShottKit/Recognize/SensitiveText.swift` — pure string matching over one line of recognized text, tested without Vision.
  - `:54-55` the named-code pattern (digits only):
    ```swift
        nonisolated(unsafe) private static let code = regex(
            #"\b(?:code|otp|pin|passcode|password|verification)\b\D{0,16}?(\d{4,8})\b"#)
    ```
  - `:61-63` the assigned-value pattern (round 2 version):
    ```swift
        nonisolated(unsafe) private static let assigned = regex(
            #"(?<![A-Z0-9])(?:api[_-]?key|token|secret|password|passwd)"#
                + #"(?:[_-](?:access|key|id|token|secret|value|hash)){0,3}\s*[:=]\s*["']?([^\s"']{8,})"#)
    ```
  - `:76-78` the pattern list; the second element is the capture group to hide:
    ```swift
        nonisolated(unsafe) private static let patterns: [(NSRegularExpression, Int)] = [
            (email, 0), (card, 0), (iban, 0), (ipv4, 0), (code, 1), (codeFirst, 1), (assigned, 1), (secret, 0),
        ]
    ```
  - `regex(_:caseInsensitive:)` builds patterns; default is case-insensitive. Overlapping ranges are merged by `ranges(in:)`.
- `ShottKit/Recognize/TextFinder.swift:95-102`:
  ```swift
      private static func textRequest(for region: Region) -> VNRecognizeTextRequest {
          let request = VNRecognizeTextRequest()
          request.recognitionLevel = .accurate
          request.usesLanguageCorrection = true
          // Vision skips text shorter than 1/32 of the image height by default; screenshots have smaller text.
          request.minimumTextHeight = Float(min(1.0 / 32.0, 12.0 / Double(region.image.height)))
          return request
      }
  ```
  Used by `wordBoxes` (text boxes), `sensitiveBoxes` (auto-hide; it then sets `usesLanguageCorrection = false`) and `recognize` (Text tool).
- Tests:
  - `Tests/ShottKitTests/SensitiveTextTests.swift` — `found(_:)` helper returns the hidden substrings; parameterized `@Test(arguments:)` cases; negative cases such as `leavesAWordThatOnlyStartsLikeAKeyNameAlone` and `leavesFileNamesVersionsAndIdentifiersAlone`. Match that style: one sentence of why above each test.
  - `Tests/ShottKitTests/OCRTests.swift` — `@Suite(.serialized)`, real Vision on the simulator with `Fixtures.text([...], width:height:fontSize:)`.
  - `Tests/ShottKitTests/SensitivePerfTests.swift` — `aFullScreenshotIsReadOnce` holds a ceiling on one full-screen `sensitiveBoxes` pass and prints `perf sensitive_scan_ms=...`.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Lint (needs Docker) | `scripts/swift-format.sh lint` | exit 0 |
| Fix style (needs Docker) | `scripts/swift-format.sh fix` | rewrites files in place |
| Fix style without Docker | after a red lint job: `gh run download <run-id> -n swift-format-patch && git apply swift-format.patch` | patch applies |
| Push the branch for CI | `git push -u origin HEAD:advisor/007-auto-hide-recall` | branch on origin |
| Start CI | `gh workflow run ci.yml --ref advisor/007-auto-hide-recall` | "Created workflow_dispatch event" |
| Find the run id | `sleep 10; gh run list --workflow ci.yml --branch advisor/007-auto-hide-recall -L 1 --json databaseId -q '.[0].databaseId'` | a number |
| Wait for CI | `scripts/ci-watch.sh <run-id>` | exit 0; every job `=success` or `=skipped` |
| Read failures | `gh run view <run-id> --log \| grep -E "recorded an issue\|error: -\[\|: error:" \| head -40` | (only on failure) |
| Read perf lines | `gh run view <run-id> --log \| grep -E "perf (sensitive|ocr)"` | the scan time, compare with a main run |

There is no Mac. CI on GitHub Actions (`macos-26`) is the only compiler and test runner. A macOS run often queues for 20 minutes or more; one run per finished change is the norm, not one per step. `scripts/ci-watch.sh` reruns jobs cancelled for lack of a runner (up to 3 times) and exits 0 only when every job passed.

## Scope

**In scope**: `ShottKit/Recognize/SensitiveText.swift`, `ShottKit/Recognize/TextFinder.swift` (`textRequest` only), `Tests/ShottKitTests/SensitiveTextTests.swift`, `Tests/ShottKitTests/OCRTests.swift`.

**Out of scope** (deferred on purpose, see Maintenance notes): joining neighbouring lines to catch wrapped details; accepting card numbers that fail Luhn; unlabelled lowercase hex keys (they collide with commit hashes); faces or QR codes. Do not change the perf ceilings.

## Git workflow

- Branch: `advisor/007-auto-hide-recall`.
- Commits: semantic, matching `git log` (for example `fix(redact): auto-hide short passwords and bearer tokens`). Simple English, no "comprehensive". release-please builds the changelog from `feat` and `fix`. End each commit message with the attribution lines your operator requires.
- Push only this branch, to run CI. Do NOT push to `main` and do NOT open a PR unless the operator told you to. If told to land it, follow AGENTS.md: CI green on the branch, `git rebase origin/main`, then `git push origin HEAD:main`. Never force-push `main`.

## Steps

### Step 0: Branch from current main

```bash
git fetch origin
git switch -c advisor/007-auto-hide-recall origin/main
```

**Verify**: `git log -1 --format=%s` prints the latest main commit subject, and the drift check above printed nothing.

### Step 1: Write the failing pattern tests first

Add to `SensitiveTextTests`:
- `@Test(arguments: ["Password: hunter2", "password=ab12", "PIN: 7x9q", "Passcode: 2580"])` `findsAShortSecretAfterItsName` → `found(line)` equals the value only (e.g. `["hunter2"]`).
- `findsABearerToken` → `found("Authorization: Bearer abc.def-ghi_jkl012345")` == `["abc.def-ghi_jkl012345"]`.
- Negative: `@Test(arguments: ["Forgot password?", "Password reset", "Pin to top", "Bearer of good news"])` `leavesAPasswordWordWithNoValueAlone` → empty.

Do not run CI for this step alone (a macOS run queues for 20+ minutes). Check by reading instead: with today's patterns, "hunter2" (7 characters) is under `assigned`'s 8-character minimum and has no 4-digit run for `code`, so the test would fail.

**Verify**: `grep -n "findsAShortSecretAfterItsName\|findsABearerToken\|leavesAPasswordWordWithNoValueAlone" Tests/ShottKitTests/SensitiveTextTests.swift` → 3 matches.

### Step 2: Add the two patterns

- `named`: a password, passcode or PIN followed by `:` or `=` and a value of 4 or more non-space characters:
  `#"(?<![A-Z0-9])(?:password|passwd|passcode|pin)\s*[:=]\s*["']?([^\s"']{4,})"#`, hide group 1.
- `bearer`: `#"\bbearer\s+([A-Za-z0-9._~+/=-]{16,})"#`, hide group 1.

Add both to `patterns` with group `1`, each with a one-line doc comment and an example, like the existing ones.

**Verify**: `grep -n "(named, 1)\|(bearer, 1)" ShottKit/Recognize/SensitiveText.swift` → both present.

### Step 3: Let Vision detect the language

In `TextFinder.textRequest`, set `request.automaticallyDetectsLanguage = true` with a comment: screenshots hold many languages; reading en-US only shrank a text box to its Latin words.

**Verify**: `grep -n "automaticallyDetectsLanguage" ShottKit/Recognize/TextFinder.swift` → 1 match.

### Step 4: OCR test for a mixed line

Add to `OCRTests`: `aTextBoxOverMixedScriptCoversTheWholeLine` — `Fixtures.text(["東京タワー 2026"], width: 1000, height: 200, fontSize: 80)`; `TextFinder.wordBoxes(in: image, rect: full)`; expect the leftmost box's `x` to be within the first quarter of the image width (the Japanese part was read). Add a control assertion first that `boxes` is not empty.

### Step 5: CI and perf check

Push, dispatch, wait. Compare `perf sensitive_scan_ms` with the latest green main run (`gh run list --workflow ci.yml --branch main --status success -L 1`).

**Verify**: `scripts/ci-watch.sh <run-id>` exits 0; the scan time is at most 2x main's.

## Test plan

Covered in Steps 1 and 4: 4 + 1 + 4 parameterized pattern cases, 1 OCR case. All existing `SensitiveTextTests` (including the negative ones) must still pass.

## Done criteria

- [ ] `scripts/ci-watch.sh <run-id>` exits 0
- [ ] New tests pass
- [ ] `perf sensitive_scan_ms` at most 2x the latest green main run
- [ ] `git diff --name-only origin/main` lists only in-scope files
- [ ] `plans/README.md` row 007 updated

## STOP conditions

- An excerpt does not match the live code (drift).
- An existing negative test starts failing after Step 2 (a false positive): do not change the old test; narrow the new pattern, and if that fails twice, STOP.
- The Step 4 control fails (the runner's Vision reads no Japanese even with detection on): drop Step 4's assertion, keep Step 3, and report.
- The scan time more than doubles: revert Step 3 and report the numbers.

## Maintenance notes

- Deferred, each needs its own false-positive study: joining two neighbouring lines (wrapped emails, IBANs, keys); card-shaped digit runs that fail Luhn next to a card word; unlabelled 32+ character hex keys. The `private_scan` analytics events (`docs/analytics.md`) can show how often auto-hide finds nothing, once PostHog queries work again (round 1 T5).
- Every new pattern needs a positive and a negative test in `SensitiveTextTests`.
