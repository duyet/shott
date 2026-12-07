import FirebaseAnalytics
import FirebaseCore
import Foundation

/// GA4 through Firebase Analytics, in the app only: the share extension stays without Firebase, under iOS's memory
/// limit. Info.plist sets `FIREBASE_ANALYTICS_COLLECTION_ENABLED` to NO, so Firebase sends nothing until
/// `Analytics` passes on a yes, and stops on a no.
@MainActor final class GoogleAnalytics: AnalyticsDestination {
    private var isCollecting: Bool?

    /// Configures Firebase when the build carries `GoogleService-Info.plist` (CI writes it from a secret). A build
    /// without it, UI tests and unit tests configure nothing.
    static func configure() -> GoogleAnalytics? {
        guard !Shott.Analytics.isDisabledByEnvironment,
            Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
        else { return nil }
        FirebaseApp.configure()
        return GoogleAnalytics()
    }

    func setCollectionEnabled(_ enabled: Bool) {
        guard enabled != isCollecting else { return }
        isCollecting = enabled
        FirebaseAnalytics.Analytics.setAnalyticsCollectionEnabled(enabled)
        // A no forgets Firebase's app instance id, as it forgets PostHog's random id.
        if !enabled { FirebaseAnalytics.Analytics.resetAnalyticsData() }
    }

    func log(_ event: AnalyticsEvent) {
        FirebaseAnalytics.Analytics.logEvent(event.googleAnalyticsName, parameters: event.googleAnalyticsParameters)
    }
}
