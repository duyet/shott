import Foundation
import Testing
@testable import Shott

private actor FakeSender: AnalyticsSender {
    private(set) var bodies: [Data] = []

    func send(_ body: Data) async {
        bodies.append(body)
    }
}

@MainActor
struct AnalyticsTests {
    private let context = AnalyticsContext(appVersion: "1.2.3", build: "45", osVersion: "26.0", device: "iPhone")

    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "AnalyticsTests.\(UUID().uuidString)"))
    }

    /// An instance the user has already said yes to, unless `answered` is false.
    private func makeAnalytics(
        sender: FakeSender = FakeSender(), defaults: UserDefaults, isActive: Bool = true, answered: Bool = true
    ) -> Analytics {
        if answered, defaults.object(forKey: Analytics.optOutKey) == nil {
            defaults.set(true, forKey: Analytics.optOutKey)
        }
        return Analytics(defaults: defaults, sender: sender, context: context, isActive: isActive)
    }

    private func distinctID(in body: Data) throws -> String {
        let root = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let batch = try #require(root["batch"] as? [[String: Any]])
        return try #require(batch.first?["distinct_id"] as? String)
    }

    @Test func optingOutClearsTheQueueAndSendsNothing() async throws {
        let sender = FakeSender()
        let analytics = makeAnalytics(sender: sender, defaults: try makeDefaults())
        analytics.track(.appOpened())
        analytics.track(.exported(.copy))
        #expect(analytics.queue.count == 2)

        analytics.setEnabled(false)
        #expect(analytics.queue.isEmpty)
        analytics.track(.appOpened())
        #expect(analytics.queue.isEmpty)
        await analytics.flush()
        #expect(await sender.bodies.isEmpty)
    }

    /// Guideline 5.1.1(ii): nothing is collected until the user says yes, and Home asks exactly once.
    @Test func nothingIsCollectedBeforeTheUserAnswers() throws {
        let defaults = try makeDefaults()
        let analytics = makeAnalytics(defaults: defaults, answered: false)
        #expect(analytics.needsConsent)
        #expect(!analytics.isEnabled)
        analytics.track(.appOpened())
        #expect(analytics.queue.isEmpty)

        analytics.setEnabled(true)
        #expect(!analytics.needsConsent)
        #expect(!makeAnalytics(defaults: defaults, answered: false).needsConsent)
    }

    @Test func theChoiceIsRemembered() throws {
        let defaults = try makeDefaults()
        #expect(makeAnalytics(defaults: defaults).isEnabled)
        makeAnalytics(defaults: defaults).setEnabled(false)
        #expect(!makeAnalytics(defaults: defaults).isEnabled)
    }

    @Test func theQueueKeepsTheNewest100() throws {
        let analytics = makeAnalytics(defaults: try makeDefaults())
        for index in 0..<150 { analytics.track(AnalyticsEvent("event", ["n": "\(index)"])) }
        #expect(analytics.queue.count == 100)
        #expect(analytics.queue.first?.properties["n"] == "50")
        #expect(analytics.queue.last?.properties["n"] == "149")
    }

    @Test func aFlushSendsOneBatchAndEmptiesTheQueue() async throws {
        let sender = FakeSender()
        let analytics = makeAnalytics(sender: sender, defaults: try makeDefaults())
        analytics.track(.editorOpened(.latest))
        analytics.track(.toolOpened(.redact))
        await analytics.flush()
        #expect(analytics.queue.isEmpty)
        #expect(await sender.bodies.count == 1)

        await analytics.flush()
        #expect(await sender.bodies.count == 1)
    }

    @Test func thePayloadIsPostHogsBatchShapeWithOnlyAnonymousProperties() throws {
        let event = AnalyticsEvent.redactionAdded(style: .erase, scope: .area)
        let data = try Analytics.payload([event], distinctID: "abc", context: context)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["api_key"] as? String == Analytics.projectKey)

        let batch = try #require(root["batch"] as? [[String: Any]])
        let sent = try #require(batch.first)
        #expect(sent["event"] as? String == "redaction_added")
        #expect(sent["distinct_id"] as? String == "abc")
        #expect(sent["timestamp"] is String)

        let properties = try #require(sent["properties"] as? [String: Any])
        #expect(
            Set(properties.keys) == [
                "style", "scope", "product", "app_version", "build", "os_version", "device", "$lib",
                "$process_person_profile", "$geoip_disable",
            ])
        #expect(properties["style"] as? String == "erase")
        #expect(properties["scope"] as? String == "area")
        #expect(properties["product"] as? String == "shott")
        #expect(properties["app_version"] as? String == "1.2.3")
        #expect(properties["build"] as? String == "45")
        #expect(properties["os_version"] as? String == "26.0")
        #expect(properties["device"] as? String == "iPhone")
        #expect(properties["$process_person_profile"] as? Bool == false)
    }

    @Test func theRandomIDStaysTheSameUntilOptOut() async throws {
        let sender = FakeSender()
        let analytics = makeAnalytics(sender: sender, defaults: try makeDefaults())

        analytics.track(.appOpened())
        await analytics.flush()
        analytics.track(.appOpened())
        await analytics.flush()
        let first = try distinctID(in: await sender.bodies[0])
        #expect(UUID(uuidString: first) != nil)
        #expect(try distinctID(in: await sender.bodies[1]) == first)

        analytics.setEnabled(false)
        analytics.setEnabled(true)
        analytics.track(.appOpened())
        await analytics.flush()
        #expect(try distinctID(in: await sender.bodies[2]) != first)
    }

    @Test func nothingIsSentWhenInactive() async throws {
        let sender = FakeSender()
        let analytics = makeAnalytics(sender: sender, defaults: try makeDefaults(), isActive: false)
        analytics.track(.appOpened())
        await analytics.flush()
        #expect(analytics.queue.isEmpty)
        #expect(await sender.bodies.isEmpty)
    }

    @Test func appOpenedFiresOncePerForeground() throws {
        let analytics = makeAnalytics(defaults: try makeDefaults())
        analytics.appDidBecomeActive()
        analytics.appDidBecomeActive()
        #expect(analytics.queue.map(\.name) == ["app_opened"])
        analytics.appDidEnterBackground()
        analytics.appDidBecomeActive()
        #expect(analytics.queue.count == 2)
    }

    @Test func copiedTextIsReportedAsABucketNeverAsText() {
        #expect(AnalyticsEvent.textCopied(lineCount: 1).properties == ["lines": "1"])
        #expect(AnalyticsEvent.textCopied(lineCount: 4).properties == ["lines": "2-5"])
        #expect(AnalyticsEvent.textCopied(lineCount: 12).properties == ["lines": "6-20"])
        #expect(AnalyticsEvent.textCopied(lineCount: 300).properties == ["lines": "21+"])
    }

    @Test func aCrashReportKeepsOnlyTheInnermostBinaryName() {
        let tree = """
            {"callStacks":[
              {"threadAttributed":false,"callStackRootFrames":[{"binaryName":"libsystem_pthread.dylib","subFrames":[]}]},
              {"threadAttributed":true,"callStackRootFrames":[{"binaryName":"dyld","subFrames":[
                {"binaryName":"Shott","subFrames":[{"binaryName":"CoreGraphics","subFrames":[]}]}]}]}
            ]}
            """
        #expect(CrashReporter.topBinaryName(in: Data(tree.utf8)) == "CoreGraphics")
        #expect(CrashReporter.topBinaryName(in: Data("not json".utf8)) == nil)
    }
}
