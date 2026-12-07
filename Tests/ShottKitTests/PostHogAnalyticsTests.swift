import Foundation
import Testing
@testable import Shott

struct PostHogAnalyticsTests {
    private let context = AnalyticsContext(appVersion: "1.2.3", build: "45", osVersion: "26.0", device: "iPhone")

    /// The SDK sends what the hand-written sender sent: the event's labels and the context, nothing else.
    @Test func anEventCarriesOnlyItsLabelsAndTheContext() {
        let event = AnalyticsEvent.redactionAdded(style: .erase, scope: .area)
        let properties = PostHogAnalytics.properties(for: event, context: context)
        #expect(
            Set(properties.keys) == [
                "style", "scope", "product", "app_version", "build", "os_version", "device", "$geoip_disable",
            ])
        #expect(properties["style"] as? String == "erase")
        #expect(properties["scope"] as? String == "area")
        #expect(properties["product"] as? String == "shott")
        #expect(properties["app_version"] as? String == "1.2.3")
        #expect(properties["build"] as? String == "45")
        #expect(properties["os_version"] as? String == "26.0")
        #expect(properties["device"] as? String == "iPhone")
        #expect(properties["$geoip_disable"] as? Bool == true)
    }

    /// Events the SDK makes on its own (an opt-in, a screen view, a crash) would be data the privacy answers do not
    /// list, so only the app's events go out.
    @Test func onlyTheAppsOwnEventsGoOut() {
        for name in AnalyticsEvent.Name.allCases { #expect(PostHogAnalytics.allows(name.rawValue)) }
        #expect(!PostHogAnalytics.allows("$opt_in"))
        #expect(!PostHogAnalytics.allows("$screen"))
        #expect(!PostHogAnalytics.allows("$exception"))
        #expect(!PostHogAnalytics.allows("Application Opened"))
    }

    @Test func theSDKsDeviceAndSessionPropertiesAreDropped() {
        let sent: [String: Any] = [
            "tool": "crop", "product": "shott", "$lib": "posthog-ios", "$lib_version": "4.2.9", "$geoip_disable": true,
            "$device_model": "iPhone17,1", "$locale": "en_US", "$timezone": "Asia/Ho_Chi_Minh", "$session_id": "abc",
            "$network_wifi": true, "$screen_width": 402,
        ]
        #expect(
            Set(PostHogAnalytics.keptProperties(sent).keys) == [
                "tool", "product", "$lib", "$lib_version", "$geoip_disable",
            ])
    }
}
