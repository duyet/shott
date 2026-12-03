# Analytics

Shott sends a few anonymous events to PostHog after the user agrees (`App/Analytics/Analytics.swift`). The PostHog project is shared with other apps, so every query filters `properties.product = 'shott'` and a time range. Values are labels or bands chosen in code. Nothing typed, recognized or read from an image is sent.

## Events

| Event | Properties | Answers |
| --- | --- | --- |
| `app_opened` | | How many sessions |
| `editor_opened` | `source` | Where edits start |
| `private_scan` | `trigger` (open, wand), `outcome` (hidden, none, failed), `count`, `duration` | Does auto-hide work, and how long does Vision take |
| `tool_opened` | `tool` | Which tools are used |
| `redaction_added` | `style`, `scope` | How people hide things by hand |
| `backdrop_chosen` | `kind` | Which backdrops are used |
| `text_copied` | `lines` | Is the Text tool used |
| `exported` | `method`, `backdrop` (yes, no), `redactions`, `seconds`, `taps` | Does the core loop end, with what, and how fast |
| `open_failed` | `source` | Where opening an image fails |
| `export_failed` | `method`, `reason` (redaction, photos_denied, save_failed) | Where exports break |
| `preview_failed` | | Renders that fail (once per edit) |
| `editor_closed` | `exports` (0, 1, 2+), `edited` (yes, no), `seconds`, `taps` | Drop-off: an edit closed with no export |
| `crash_reported` | `exception_type`, `signal`, `termination_reason`, `top_binary`, `crashed_app_version` | Crashes, from MetricKit |

Every event also carries `product`, `app_version`, `build`, `os_version` and `device`.

## Queries

Core loop: of the edits that closed, how many were exported.

```sql
SELECT properties.exports AS exports, properties.edited AS edited, count() AS edits
FROM events
WHERE event = 'editor_closed' AND properties.product = 'shott' AND timestamp > now() - INTERVAL 14 DAY
GROUP BY exports, edited ORDER BY edits DESC
```

Time to export, and what the picture had.

```sql
SELECT properties.seconds AS seconds, properties.backdrop AS backdrop, properties.redactions AS redactions, count() AS exports
FROM events
WHERE event = 'exported' AND properties.product = 'shott' AND timestamp > now() - INTERVAL 14 DAY
GROUP BY seconds, backdrop, redactions ORDER BY exports DESC
```

Auto-hide outcome and scan time, and every failure.

```sql
SELECT event, properties.trigger AS trigger, properties.outcome AS outcome, properties.duration AS duration,
       properties.reason AS reason, count() AS n
FROM events
WHERE event IN ('private_scan', 'export_failed', 'preview_failed', 'crash_reported')
  AND properties.product = 'shott' AND timestamp > now() - INTERVAL 14 DAY
GROUP BY event, trigger, outcome, duration, reason ORDER BY n DESC
```

## Rules for a new event

- It must answer a question about the core loop or a failure. Write the question in the table above.
- Send labels and bands only (`countBucket`, `secondsBucket`). Never text, file names, sizes or exact times.
- If it collects a new kind of data, update both `PrivacyInfo.xcprivacy` files, the App Privacy table in `docs/launch/app-store.md` and `site/src/pages/privacy.tsx`, and tell the owner to change the answers in App Store Connect.
