import Foundation
import Testing
@testable import Shott

@MainActor
private final class FakeMirror: AnalyticsMirror {
    private(set) var collection: [Bool] = []
    private(set) var logged: [AnalyticsEvent.Name] = []

    func setCollectionEnabled(_ enabled: Bool) { collection.append(enabled) }
    func log(_ event: AnalyticsEvent) { logged.append(event.name) }
}

private struct NoSender: AnalyticsSender {
    func send(_ body: Data) async -> Bool { true }
}

@MainActor
struct GoogleAnalyticsTests {
    private let context = AnalyticsContext(appVersion: "1", build: "1", osVersion: "26.0", device: "iPhone")

    private func makeAnalytics(_ defaults: UserDefaults, outbox: URL? = nil) -> Analytics {
        Analytics(
            defaults: defaults, sender: NoSender(), context: context,
            outbox: outbox ?? FileManager.default.temporaryDirectory.appending(path: "GA4Outbox-\(UUID().uuidString)"))
    }

    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "GoogleAnalyticsTests.\(UUID().uuidString)"))
    }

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

    /// Firebase must send nothing before a yes and stop on a no, in step with PostHog.
    @Test func theMirrorFollowsTheAnswer() throws {
        let analytics = makeAnalytics(try makeDefaults())
        let mirror = FakeMirror()
        analytics.attach(mirror)
        #expect(mirror.collection == [false])
        analytics.track(.appOpened())
        #expect(mirror.logged.isEmpty)

        analytics.setEnabled(true)
        analytics.track(.toolOpened(.crop))
        #expect(mirror.collection.last == true)
        #expect(mirror.logged == [.toolOpened])

        analytics.setEnabled(false)
        analytics.track(.appOpened())
        #expect(mirror.collection.last == false)
        #expect(mirror.logged == [.toolOpened])
    }

    /// The share extension can answer no while the app is alive.
    @Test func anOptOutMadeElsewhereReachesTheMirror() throws {
        let defaults = try makeDefaults()
        defaults.set(true, forKey: Analytics.optOutKey)
        let analytics = makeAnalytics(defaults)
        let mirror = FakeMirror()
        analytics.attach(mirror)
        #expect(mirror.collection == [true])

        defaults.set(false, forKey: Analytics.optOutKey)
        analytics.reloadAnswer()
        #expect(mirror.collection.last == false)
    }

    /// Events the share extension hands off reach GA4 too, since they never pass through the app's `track`.
    @Test func handedOffEventsReachTheMirror() throws {
        let defaults = try makeDefaults()
        defaults.set(true, forKey: Analytics.optOutKey)
        let outbox = FileManager.default.temporaryDirectory.appending(path: "GA4Outbox-\(UUID().uuidString)")
        let extensionSide = makeAnalytics(defaults, outbox: outbox)
        extensionSide.track(.editorOpened(.share))
        extensionSide.handOff()

        let app = makeAnalytics(defaults, outbox: outbox)
        let mirror = FakeMirror()
        app.attach(mirror)
        app.drainHandedOff()
        #expect(mirror.logged == [.editorOpened])
    }
}
