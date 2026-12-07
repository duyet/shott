import Foundation
import PostHog

/// PostHog through its iOS SDK, in the app only. Events carry what the hand-written sender sent before: the event's
/// labels and `AnalyticsContext`, with no person profile and no GeoIP. The SDK is set up on the first yes, so nothing
/// reaches PostHog before one, and every automatic capture is off: no lifecycle events, screen views, autocapture,
/// session replay, surveys, feature flags, error tracking or logs. `allows` and `keptProperties` drop any other event
/// or SDK property before it is sent.
@MainActor final class PostHogAnalytics: AnalyticsDestination {
    nonisolated static let projectKey = "phc_zDtvVmy8TQ257DSQ9kRm54s4bmUw8PvUnXCa9LhmhYNZ"
    nonisolated static let host = "https://us.i.posthog.com"
    /// The SDK's own properties that still go out: which library sent the event, and no GeoIP lookup.
    nonisolated static let sdkPropertiesKept: Set<String> = ["$lib", "$lib_version", "$geoip_disable"]

    private let context: AnalyticsContext
    private var isSetUp = false
    private var isCollecting: Bool?

    private init(context: AnalyticsContext) {
        self.context = context
    }

    /// Nil in UI tests and unit tests, which send nothing.
    static func make() -> PostHogAnalytics? {
        Shott.Analytics.isDisabledByEnvironment ? nil : PostHogAnalytics(context: .current())
    }

    func setCollectionEnabled(_ enabled: Bool) {
        guard enabled != isCollecting else { return }
        isCollecting = enabled
        if enabled {
            setUpIfNeeded()
            PostHogSDK.shared.optIn()
        } else if isSetUp {
            PostHogSDK.shared.reset()
            PostHogSDK.shared.optOut()
        }
    }

    func log(_ event: AnalyticsEvent) {
        guard isSetUp else { return }
        PostHogSDK.shared.capture(
            event.name.rawValue, properties: Self.properties(for: event, context: context), timestamp: event.date,
            options: ["process_person_profile": false])
    }

    private func setUpIfNeeded() {
        guard !isSetUp else { return }
        isSetUp = true
        let config = PostHogConfig(projectToken: Self.projectKey, host: Self.host)
        config.optOut = true
        config.personProfiles = .never
        config.setDefaultPersonProperties = false
        config.disableGeoIp = true
        config.captureApplicationLifecycleEvents = false
        config.captureScreenViews = false
        config.enableSwizzling = false
        config.preloadFeatureFlags = false
        config.sendFeatureFlagEvent = false
        config.sessionReplay = false
        config.surveys = false
        config.errorTrackingConfig.autoCapture = false
        let filter: BeforeSendBlock = { event in
            guard PostHogAnalytics.allows(event.event) else { return nil }
            event.properties = PostHogAnalytics.keptProperties(event.properties)
            return event
        }
        config.setBeforeSend(filter)
        PostHogSDK.shared.setup(config)
    }

    /// What the event carries, as the hand-written sender sent it.
    nonisolated static func properties(for event: AnalyticsEvent, context: AnalyticsContext) -> [String: Any] {
        var properties: [String: Any] = event.properties
        properties["product"] = Shott.Analytics.product
        properties["app_version"] = context.appVersion
        properties["build"] = context.build
        properties["os_version"] = context.osVersion
        properties["device"] = context.device
        properties["$geoip_disable"] = true
        return properties
    }

    /// Only the app's own events, never one the SDK makes itself (an opt-in, a crash, a screen).
    nonisolated static func allows(_ name: String) -> Bool {
        AnalyticsEvent.Name(rawValue: name) != nil
    }

    /// The app's labels and `sdkPropertiesKept`. The SDK's device, network, locale and session properties are dropped.
    nonisolated static func keptProperties(_ properties: [String: Any]) -> [String: Any] {
        properties.filter { !$0.key.hasPrefix("$") || sdkPropertiesKept.contains($0.key) }
    }
}
