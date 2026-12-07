/// The share extension has no PostHog SDK dependency; it hands consented events to the main app for capture.
enum PostHogCapture {
    static func capture(_ event: AnalyticsEvent, context: AnalyticsContext) -> Bool { false }

    static func capture(_ events: [AnalyticsEvent], context: AnalyticsContext) -> Bool { false }

    static func setEnabled(_ enabled: Bool) {}
}
