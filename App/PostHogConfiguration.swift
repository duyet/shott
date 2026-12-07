import Foundation
import OSLog
import PostHog

/// Configures the shared PostHog SDK once during application launch.
enum PostHogConfiguration {
    static func setup() {
        guard let projectToken = environmentValue(named: "POSTHOG_PROJECT_TOKEN") else {
            reportMissingConfiguration(named: "POSTHOG_PROJECT_TOKEN")
            return
        }
        guard let host = environmentValue(named: "POSTHOG_HOST") else {
            reportMissingConfiguration(named: "POSTHOG_HOST")
            return
        }

        let analyticsEnabled = SharedContainer.defaults.bool(forKey: Analytics.optOutKey)
        let config = PostHogConfig(projectToken: projectToken, host: host)
        config.optOut = !analyticsEnabled
        config.errorTrackingConfig.autoCapture = true
        config.appGroupIdentifier = "group.oneni.shott.app"
        config.logs.serviceName = "shott-ios"
        #if DEBUG
        config.debug = true
        config.logs.environment = "development"
        #else
        config.logs.environment = "production"
        #endif
        PostHogSDK.shared.setup(config)
        if analyticsEnabled {
            PostHogSDK.shared.optIn()
        } else {
            PostHogSDK.shared.optOut()
        }
        PostHogLog.logCaptureConfigured()
    }

    private static func environmentValue(named name: String) -> String? {
        let value = ProcessInfo.processInfo.environment[name]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    private static func reportMissingConfiguration(named name: String) {
        #if DEBUG
        Logger(subsystem: Bundle.main.bundleIdentifier ?? "oneni.shott", category: "PostHog")
            .error("\(name, privacy: .public) variable required by PostHog is missing or un-configured, this causes events to be silently missed. This error stops appearing once \(name, privacy: .public) is configured")
        #endif
    }
}
