# Plan 017: Auto-hide catches accented emails, quoted key names and an address that ends a sentence

> **Executor instructions**: Follow this plan step by step. Run every verification and confirm the expected
> result before the next step. If anything in "STOP conditions" occurs, stop and report. Do not improvise.
> The swarm manager maintains `plans/README.md`; report your result to the manager.
>
> **Drift check (run first)**: `git diff --stat bc7bbed..HEAD -- ShottKit/Recognize/SensitiveText.swift Tests/ShottKitTests/SensitiveTextTests.swift`
> If an in-scope file changed since this plan was written, compare the "Current state" excerpts with the live
> code first. A mismatch is a STOP condition.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: security
- **Planned at**: commit `bc7bbed`, 2026-12-04
- **Worker**: W3 (kit)

## Why this matters

Auto-hide runs on every new screenshot and says "Hid N private details". Four pattern gaps leave a detail fully
or half readable while the app reports success: emails with accented letters, JSON-style secrets with a quoted
key name, an IP address followed by a period, and a hex key after any word containing "sha" (such as "Shared").

## Current state

`ShottKit/Recognize/SensitiveText.swift` holds every pattern. All are `NSRegularExpression` (ICU), case-insensitive
unless noted. Tests are in `Tests/ShottKitTests/SensitiveTextTests.swift` (Swift Testing).

```swift
// :47-48  ASCII only
private static let email = regex(
    #"[A-Z0-9._%+-]+@[A-Z0-9-]+(?:\.[A-Z0-9-]+)*\.[A-Z]{2,}"#)
// :52-53  the last lookahead refuses a trailing period
private static let ipv4 = regex(
    #"(?<!ersion )(?<![\w.])(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?![\w.])"#)
// :62-63  needs [:=] right after the name, so "password": fails on the closing quote
private static let named = regex(
    #"(?<![A-Z0-9])(?:password|passwd|passcode|pin)\s*[:=]\s*["']?([^\s"']{4,})"#)
// :68-70  the same
private static let assigned = regex(
    #"(?<![A-Z0-9])(?:api[_-]?key|token|secret|password|passwd)"#
        + #"(?:[_-](?:access|key|id|token|secret|value|hash)){0,3}\s*[:=]\s*["']?([^\s"']{8,})"#)
// :140-144  substring match
private static func followsDigestLabel(in ns: NSString, before location: Int) -> Bool {
    let start = max(0, location - 14)
    let context = ns.substring(with: NSRange(location: start, length: location - start)).lowercased()
    return ["sha", "md5", "commit", "checksum", "digest", "hash"].contains { context.contains($0) }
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

**In scope**: `ShottKit/Recognize/SensitiveText.swift`, `Tests/ShottKitTests/SensitiveTextTests.swift`.

**Out of scope**: new kinds of detail (SSN, passport numbers, faces, QR codes) need a false-positive study and an owner decision; `TextFinder.swift`; uppercase hex keys.

## Git workflow

- The swarm works on `main` in the shared checkout. Touch only your in-scope files. Take the git lock the manager names (`flock`) around every git command.
- Semantic commits, simple English. Example from this repo: `fix(backdrop): build the swatch row before the scroll reader`.
- Do not push, tag or release unless the manager told you to. Never force-push `main`. No PRs.

## Steps

### Step 1: Write the failing tests first

Add to `SensitiveTextTests.swift`, following the file's existing style. "Hidden" means the returned ranges cover
the named substring; "left alone" means no range.

| Line | Must be hidden |
|---|---|
| `Mail jürgen.müller@firma.de today` | `jürgen.müller@firma.de` (the whole address) |
| `josé@example.com` | all of it |
| `info@münchen.de` | all of it |
| `o'brien@example.com` | all of it |
| `"password": "Hunter2Xyz"` | `Hunter2Xyz` |
| `{"pin":"7x9q"}` | `7x9q` |
| `"api_key": "abcd1234efgh5678"` | `abcd1234efgh5678` |
| `Connect to 192.168.1.20.` | `192.168.1.20` |
| `Shared key a3f9c1e7b2d84f60a5b2c9d1e8f7a3b4` | the 32 hex characters |

| Line | Must be left alone |
|---|---|
| `Forgot password?` | nothing hidden |
| `Version 1.2.3.4.5` and `build 10.0.0.1.foo` | nothing hidden |
| `sha256 9f86d081884c7d659a2feaa0c55ad015` | nothing hidden |
| `commit: 9f86d081884c7d659a2feaa0c55ad015` | nothing hidden |

### Step 2: Fix the patterns

- `email`: `#"[\p{L}\p{N}._%+'-]+@[\p{L}\p{N}-]+(?:\.[\p{L}\p{N}-]+)*\.\p{L}{2,}"#`
- `ipv4`: replace the final `(?![\w.])` with `(?!\w|\.\w)`. A period followed by a space or the end is allowed.
- `named`: insert `["']?` before `\s*[:=]`.
- `assigned`: insert `["']?` before `\s*[:=]` in the second line.
- `followsDigestLabel`: match whole words. Replace the `contains` line with a search of `context` for the regular expression `\b(?:sha[-\d]*|md5|commit|checksum|digest|hash)\b` (`context.range(of: pattern, options: .regularExpression) != nil`).

**Verify**: one CI run green, every new case passing, and no existing case in `SensitiveTextTests`, `SensitiveTextHidesTests` or `SensitivePerfTests` changed or failing.

## Done criteria

- [ ] All 13 new cases exist and pass in CI
- [ ] `grep -n '\\p{L}' ShottKit/Recognize/SensitiveText.swift` matches the email pattern
- [ ] Only the two in-scope files changed

## STOP conditions

- The code at the locations in "Current state" does not match the excerpts.
- A verification fails twice after a reasonable fix attempt.
- The fix needs a file outside the in-scope list (another worker owns it). Report the exact change you need.
- An existing "ordinary text is left alone" test fails after step 2. Report which line; do not loosen that test.
- `SensitivePerfTests` gets slower than its limit.

## Maintenance notes

- The "sha" word list is a deny list for public checksums. A key after the word "hash" is still skipped on purpose.
- Rejected earlier and still rejected: unlabelled lowercase hex shorter than 32, Luhn near misses, wrapped lines (see `plans/README.md`).
