# Plan 040: The site ingest relay only fetches the two PostHog hosts

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report — do not improvise. Do not update `plans/README.md`. The reviewer maintains the index.
>
> **Drift check (run first)**: `git diff --stat bc7cf31..HEAD -- site/worker.js site/scripts/site.test.mjs`
> If either file changed since this plan was written, compare the excerpts below
> against the live code. On a mismatch, STOP.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: security
- **Planned at**: commit `bc7cf31`, 2026-12-25

## Why this matters

`site/worker.js` relays `/ingest/*` to PostHog so the site's own analytics are not dropped by blockers. It picks a host from the raw path, then builds a URL with `new URL(path, base)`. That constructor can change the host after the prefix check. The worker then fetches whatever URL comes back and returns the body on `shott.duyet.net`. After this change, a path that does not stay on `us.i.posthog.com` or `us-assets.i.posthog.com` is a 404, and the three paths the site already uses still relay.

## Current state

- `site/worker.js` — the Cloudflare worker. `ingestTarget` is exported and covered by `site/scripts/site.test.mjs`.
- `site/package.json` — `"test": "node --test scripts/site.test.mjs"`.

```javascript
export function ingestTarget(url) {
  const path = url.pathname.slice("/ingest".length) || "/";
  const host = path.startsWith("/static/") || path.startsWith("/array/") ? SCRIPTS : EVENTS;
  return new URL(path + url.search, "https://" + host);
}
```

`fetch` calls `fetch(ingestTarget(url), ...)` whenever `pathname` starts with `/ingest/`. Cookies are already stripped. `redirect` is `"manual"`.

The existing test asserts these three targets:

- `/ingest/e/?ip=0&ver=1` → `https://us.i.posthog.com/e/?ip=0&ver=1`
- `/ingest/flags/?v=2` → `https://us.i.posthog.com/flags/?v=2`
- `/ingest/static/array.js` → `https://us-assets.i.posthog.com/static/array.js`

Do not narrow the allowed paths to only those three. PostHog's script posts to other paths on the same two hosts. The check is the host after `new URL` resolves, not a path allowlist.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Tests | `npm test` from `site/` | exit 0 |

## Scope

**In scope**:

- `site/worker.js`
- `site/scripts/site.test.mjs`

**Out of scope**:

- `site/index.html`, `site/wrangler.jsonc`, analytics in the iOS app.
- Do not add a comment that explains how to leave the pinned host.

## Git workflow

- Branch: `advisor/040-ingest-host`
- One commit: `fix(site): refuse an ingest path that leaves PostHog`
- Do not push.

## Steps

### Step 1: Refuse a resolved host that is not pinned

Change `ingestTarget` so it returns `null` when the URL built from the path is not `https` on exactly `EVENTS` or `SCRIPTS` (the host chosen for that path). Also return `null` when the URL has a username or password, or when `new URL` throws.

In `fetch`, when the path starts with `/ingest/` and `ingestTarget` returns `null`, return `new Response("Not found", { status: 404 })` and do not call `fetch`.

Keep the cookie strip and `redirect: "manual"` for the paths that stay pinned.

**Verify**: `npm test` from `site/` → exit 0. The three existing targets still match.

### Step 2: Lock the refusal

In `site/scripts/site.test.mjs`, add assertions on `ingestTarget`:

- A path under `/ingest/` whose resolved host is not one of the two constants returns `null`. Use one scheme-relative path and one path that uses a backslash. Do not comment on why.
- The three existing targets are unchanged.

**Verify**: `npm test` from `site/` → exit 0, and the new assertions are in the file (`grep -n "ingestTarget" scripts/site.test.mjs` from `site/` shows the new cases).

## Test plan

Extend the existing test `"the worker relays /ingest to PostHog..."`. Do not add a network call. `globalThis.fetch` in that test must never see an off-host URL.

## Done criteria

- [ ] `npm test` in `site/` exits 0
- [ ] `ingestTarget` returns `null` for a resolved host other than the two constants
- [ ] `/ingest/e/`, `/ingest/flags/`, and `/ingest/static/array.js` still resolve as before
- [ ] `git status` shows only the two in-scope files

## STOP conditions

- The `ingestTarget` excerpt above is not what is in the file.
- A path the existing test expects would return `null`.
- `npm test` fails twice after a fix attempt.

## Maintenance notes

A new PostHog host means a new constant next to `EVENTS` and `SCRIPTS`, plus one assertion. Do not fetch first and check the host after.
