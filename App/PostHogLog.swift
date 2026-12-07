import PostHog

/// Emits only purpose-written application lifecycle logs through PostHog's native logger.
enum PostHogLog {
    static func logCaptureConfigured() {
        PostHogSDK.shared.logger?.info(
            "posthog_log_capture_configured",
            attributes: ["event": "posthog_log_capture_configured"]
        )
    }

    static func applicationReady() {
        PostHogSDK.shared.logger?.info(
            "application_ready",
            attributes: ["event": "application_ready"]
        )
    }

    static func applicationEnteredBackground() {
        PostHogSDK.shared.logger?.info(
            "application_entered_background",
            attributes: ["event": "application_entered_background"]
        )
    }
}
