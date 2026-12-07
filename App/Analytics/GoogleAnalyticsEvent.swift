import Foundation

/// What GA4 accepts from `Analytics.logEvent` in Firebase: names of letters, digits and underscores that start with a
/// letter, at most 40 characters, with no reserved name or prefix; at most 25 parameters; string values at most 100
/// characters.
enum GoogleAnalyticsRules {
    static let maxNameLength = 40
    static let maxParameters = 25
    static let maxValueLength = 100
    static let reservedPrefixes = ["firebase_", "google_", "ga_"]
    /// Events Firebase logs itself, so the app may not log them.
    static let reservedEventNames: Set<String> = [
        "ad_activeview", "ad_click", "ad_exposure", "ad_impression", "ad_query", "ad_reward", "adunit_exposure",
        "app_background", "app_clear_data", "app_exception", "app_install", "app_remove", "app_store_refund",
        "app_update", "app_upgrade", "dynamic_link_app_open", "dynamic_link_app_update", "dynamic_link_first_open",
        "error", "first_open", "first_visit", "in_app_purchase", "notification_dismiss", "notification_foreground",
        "notification_open", "notification_receive", "notification_send", "os_update", "screen_view", "session_start",
        "user_engagement",
    ]
    static let reservedParameterNames: Set<String> = [
        "cid", "currency", "customer_id", "customerid", "dclid", "gclid", "session_id", "sessionid", "sfmc_id", "sid",
        "srsltid", "uid", "user_id", "userid",
    ]

    static func isValidName(_ name: String) -> Bool {
        guard let first = name.unicodeScalars.first, name.count <= maxNameLength else { return false }
        let letters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
        let allowed = letters.union(CharacterSet(charactersIn: "0123456789_"))
        return letters.contains(first) && name.unicodeScalars.allSatisfy(allowed.contains)
            && !reservedPrefixes.contains { name.hasPrefix($0) }
    }

    static func isValidEventName(_ name: String) -> Bool {
        isValidName(name) && !reservedEventNames.contains(name)
    }
}

extension AnalyticsEvent {
    /// GA4 takes PostHog's name as it is: every `Name` meets `GoogleAnalyticsRules`, and a test checks each one.
    var googleAnalyticsName: String { name.rawValue }

    /// The same labels PostHog gets, minus any GA4 refuses: a bad or reserved name is dropped, a value is cut to 100
    /// characters (a MetricKit termination reason can be longer), and only the first 25 names by sort order are kept.
    var googleAnalyticsParameters: [String: String] {
        let kept = properties.keys.sorted()
            .filter {
                GoogleAnalyticsRules.isValidName($0) && !GoogleAnalyticsRules.reservedParameterNames.contains($0)
            }
            .prefix(GoogleAnalyticsRules.maxParameters)
        return Dictionary(
            uniqueKeysWithValues: kept.map { key in
                (key, String(properties[key, default: ""].prefix(GoogleAnalyticsRules.maxValueLength)))
            })
    }
}
