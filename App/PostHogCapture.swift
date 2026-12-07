import PostHog

/// Sends the existing anonymous action contract through the app's configured PostHog SDK.
enum PostHogCapture {
    static func capture(_ event: AnalyticsEvent, context: AnalyticsContext) -> Bool {
        var properties = event.properties.mapValues { $0 as Any }
        properties["product"] = Analytics.product
        properties["app_version"] = context.appVersion
        properties["build"] = context.build
        properties["os_version"] = context.osVersion
        properties["device"] = context.device
        properties["$lib"] = "shott-ios"
        properties["$process_person_profile"] = false
        properties["$geoip_disable"] = true
        PostHogSDK.shared.capture(
            event.name,
            properties: properties,
            timestamp: event.date,
            options: ["process_person_profile": false]
        )
        return true
    }

    static func capture(_ events: [AnalyticsEvent], context: AnalyticsContext) -> Bool {
        events.forEach { _ = capture($0, context: context) }
        return true
    }

    static func setEnabled(_ enabled: Bool) {
        if enabled {
            PostHogSDK.shared.optIn()
        } else {
            PostHogSDK.shared.optOut()
        }
    }
}
