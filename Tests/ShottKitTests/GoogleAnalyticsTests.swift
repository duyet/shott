import Foundation
import Testing
@testable import Shott

@MainActor
struct GoogleAnalyticsTests {
    /// GA4 drops an event whose name breaks its rules, so a new event with such a name would vanish from GA4 only.
    @Test(arguments: AnalyticsEvent.Name.allCases)
    func everyEventNameIsOneGA4Accepts(_ name: AnalyticsEvent.Name) {
        let ga4Name = AnalyticsEvent(name).googleAnalyticsName
        #expect(ga4Name == name.rawValue)
        #expect(GoogleAnalyticsRules.isValidEventName(ga4Name), "\(ga4Name) breaks GA4's naming rules")
    }

    @Test func theRulesRefuseWhatGA4Refuses() {
        #expect(!GoogleAnalyticsRules.isValidEventName("session_start"))
        #expect(!GoogleAnalyticsRules.isValidEventName("firebase_open"))
        #expect(!GoogleAnalyticsRules.isValidEventName("1st_open"))
        #expect(!GoogleAnalyticsRules.isValidEventName("app-opened"))
        #expect(!GoogleAnalyticsRules.isValidEventName(String(repeating: "a", count: 41)))
        #expect(GoogleAnalyticsRules.isValidEventName(String(repeating: "a", count: 40)))
    }

    /// GA4 gets the labels PostHog gets.
    @Test func parametersAreThePostHogLabels() {
        let scan = AnalyticsEvent.privateScan(trigger: .open, outcome: .hidden, count: 3, took: .milliseconds(400))
        #expect(scan.googleAnalyticsParameters == scan.properties)
        let closed = AnalyticsEvent.editorClosed(exports: 1, edited: true, after: .seconds(20), taps: 4)
        #expect(closed.googleAnalyticsParameters == closed.properties)
    }

    /// A MetricKit termination reason can run past GA4's 100 characters, which would drop the value.
    @Test func longValuesAreCutAndRefusedNamesDropped() {
        let reason = String(repeating: "x", count: 300)
        let event = AnalyticsEvent(.crashReported, ["termination_reason": reason, "user_id": "1", "_x": "1"])
        #expect(event.googleAnalyticsParameters == ["termination_reason": String(repeating: "x", count: 100)])
    }

    @Test func atMost25Parameters() {
        let properties = Dictionary(uniqueKeysWithValues: (0..<30).map { ("p\($0)", "v") })
        #expect(AnalyticsEvent(.appOpened, properties).googleAnalyticsParameters.count == 25)
    }
}
