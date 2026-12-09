# Analytics

Shott sends a few anonymous events to PostHog and to Google Analytics 4 after the user agrees (`App/Analytics/Analytics.swift`). The PostHog project is shared with other apps, so every query filters `properties.product = 'shott'` and a time range. Values are labels or bands chosen in code. Nothing typed, recognized or read from an image is sent.

## PostHog and GA4

| | PostHog | GA4 |
| --- | --- | --- |
| How | posthog-ios 4.2.9 through `PostHogAnalytics` | Firebase Analytics 13.2.0 (`FirebaseAnalyticsCore`, no IDFA) through `GoogleAnalytics` |
| Where | App only | App only |
| Events | Every event below | The same events, with the same names and properties |
| Id | The SDK's anonymous id, reset on opt-out (`reset`). No person profiles | Firebase's app instance id, reset on opt-out (`resetAnalyticsData`) |
| Extra fields | `product`, `app_version`, `build`, `os_version`, `device`, `$lib`, `$lib_version` | None added. GA4 records the app version, OS and device model itself |
| Location | Off (`disableGeoIp`, `$geoip_disable`) | GA4 derives a coarse location from the IP address |

Both are `AnalyticsDestination`s: `Analytics` passes each event to them as it is tracked, and the SDKs batch and send, also when the app goes to the background. The share extension links neither SDK. It writes its events to a file in the App Group when it closes, and the app passes them on when it comes to the front (`drainHandedOff`).

Consent covers both. PostHog's SDK is set up only on the first yes, so nothing reaches PostHog before one. Its automatic captures are off (lifecycle events, screen views, autocapture, session replay, surveys, feature flags, error tracking, logs), and a `beforeSend` filter sends only `AnalyticsEvent.Name` events and drops the SDK's device, network, locale and session properties. Info.plist sets `FIREBASE_ANALYTICS_COLLECTION_ENABLED` to NO, so Firebase sends nothing before the first-launch answer. `Analytics` passes the answer to both at launch, on the Settings switch and when the share extension changes it (`reloadAnswer`). A yes stored with no consent version, or an older one (`Analytics.consentVersion`, 2 since Google Analytics joined PostHog), counts as unanswered: Home asks again and nothing is sent until the new answer. A stored no stays a no. The ad consent defaults (`GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_STORAGE`, `_AD_USER_DATA`, `_AD_PERSONALIZATION_SIGNALS`) and `GOOGLE_ANALYTICS_IDFV_COLLECTION_ENABLED` are NO.

GA4 takes each name as it is: every `AnalyticsEvent.Name` is letters, digits and underscores, at most 40 characters, with no reserved name or prefix. `GoogleAnalyticsTests` checks every name, so a new one that breaks the rules fails CI. A parameter value is cut to 100 characters, and a parameter GA4 refuses is dropped (`googleAnalyticsParameters`).

Firebase reads `GoogleService-Info.plist` from the app bundle. The file is not in the repo: it is the `GOOGLE_SERVICE_INFO_PLIST_BASE64` secret (`base64 -i GoogleService-Info.plist | gh secret set GOOGLE_SERVICE_INFO_PLIST_BASE64`). `testflight.yml` writes it into `App/Resources` before generating the project and fails without it. `ci.yml` writes it when the secret is there. A build without it, a fork for example, configures no Firebase and still sends to PostHog. UI tests and unit tests configure nothing.

To watch events arrive, run a build with the `-FIRDebugEnabled` launch argument and open DebugView in GA4. A GA4 report shows a parameter only after it is registered as a custom dimension.

## Events

| Event | Properties | Answers |
| --- | --- | --- |
| `app_opened` | | How many sessions |
| `editor_opened` | `source` | Where edits start |
| `private_scan` | `trigger` (open, wand), `outcome` (hidden, none, failed), `count`, `duration` | Does auto-hide work, and how long does Vision take |
| `tool_opened` | `tool` (backdrop, draw, arrow, text, redact, crop) | Which tools are used |
| `redaction_added` | `style`, `scope` | How people hide things by hand |
| `mark_added` | `kind` (pen, marker, arrow, note), `place` (image, backdrop) | Which marks people add, and do they put them on the backdrop. `place` is backdrop when the mark starts outside the screenshot: a line's first point, an arrow's start, a note's center. The note the Text tool opens with is not counted |
| `backdrop_chosen` | `kind` | Which backdrops are used |
| `text_copied` | `lines` | Is hold-to-copy used |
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
- Add its name to `AnalyticsEvent.Name`. `GoogleAnalyticsTests` checks it against GA4's rules.
- If it collects a new kind of data, update both `PrivacyInfo.xcprivacy` files, the App Privacy table in `docs/launch/app-store.md` and `site/src/pages/privacy.tsx`, and tell the owner to change the answers in App Store Connect.
