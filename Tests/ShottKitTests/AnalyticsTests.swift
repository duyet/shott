import Foundation
import Testing
@testable import Shott

private actor FakeSender: AnalyticsSender {
    private(set) var bodies: [Data] = []

    func send(_ body: Data) async -> Bool {
        bodies.append(body)
        return true
    }
}

private actor FlakySender: AnalyticsSender {
    private(set) var bodies: [Data] = []
    private var failures: Int

    init(failing failures: Int) { self.failures = failures }

    func send(_ body: Data) async -> Bool {
        if failures > 0 {
            failures -= 1
            return false
        }
        bodies.append(body)
        return true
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
        sender: any AnalyticsSender = FakeSender(), defaults: UserDefaults, isActive: Bool = true,
        answered: Bool = true, outbox: URL? = nil
    ) -> Analytics {
        if answered, defaults.object(forKey: Analytics.optOutKey) == nil {
            defaults.set(true, forKey: Analytics.optOutKey)
        }
        guard let outbox else {
            return Analytics(defaults: defaults, sender: sender, context: context, isActive: isActive)
        }
        return Analytics(defaults: defaults, sender: sender, context: context, isActive: isActive, outbox: outbox)
    }

    private func makeOutbox() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "AnalyticsOutbox-\(UUID().uuidString)")
    }

    private func files(in outbox: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: outbox.path)) ?? []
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
        analytics.track(.toolOpened(.crop))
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

    /// A failed open used to leave no trace, so nobody could tell how often people give up before the editor.
    @Test func aFailedOpenOnHomeSendsAnEventWithOnlyItsSource() async throws {
        let analytics = makeAnalytics(defaults: try makeDefaults())
        let model = HomeModel(analytics: analytics)
        model.paste([])
        for _ in 0..<100_000 where model.loadError == nil { await Task.yield() }

        #expect(model.loadError != nil)
        #expect(analytics.queue.map(\.name) == ["open_failed"])
        #expect(analytics.queue.first?.properties == ["source": "paste"])
    }

    /// The share sheet must not wait for the network: the extension writes its events to a file and the app sends them.
    @Test func eventsQueuedInTheExtensionAreSentByTheApp() async throws {
        let defaults = try makeDefaults()
        let outbox = makeOutbox()
        let extensionSide = makeAnalytics(defaults: defaults, outbox: outbox)
        extensionSide.track(.editorOpened(.share))
        extensionSide.track(.toolOpened(.redact))
        extensionSide.handOff()
        #expect(extensionSide.queue.isEmpty)
        #expect(files(in: outbox).count == 1)

        let sender = FakeSender()
        let app = makeAnalytics(sender: sender, defaults: defaults, outbox: outbox)
        app.appDidBecomeActive()
        #expect(app.queue.map(\.name) == ["editor_opened", "tool_opened", "app_opened"])
        #expect(app.queue.first?.properties == ["source": "share"])
        #expect(files(in: outbox).isEmpty)
        await app.flush()
        #expect(await sender.bodies.count == 1)
    }

    @Test func nothingIsHandedOffWithoutConsent() throws {
        let defaults = try makeDefaults()
        let outbox = makeOutbox()
        let extensionSide = makeAnalytics(defaults: defaults, answered: false, outbox: outbox)
        extensionSide.track(.editorOpened(.share))
        extensionSide.handOff()
        #expect(files(in: outbox).isEmpty)
    }

    /// The user can say no in Settings after the extension wrote its file and before the app reads it.
    @Test func handedOffEventsAreDroppedWhenTheAnswerTurnedOff() async throws {
        let defaults = try makeDefaults()
        let outbox = makeOutbox()
        let extensionSide = makeAnalytics(defaults: defaults, outbox: outbox)
        extensionSide.track(.editorOpened(.share))
        extensionSide.handOff()
        #expect(files(in: outbox).count == 1)

        let sender = FakeSender()
        let app = makeAnalytics(sender: sender, defaults: defaults, outbox: outbox)
        defaults.set(false, forKey: Analytics.optOutKey)
        app.drainHandedOff()
        #expect(app.queue.isEmpty)
        #expect(files(in: outbox).isEmpty)
        await app.flush()
        #expect(await sender.bodies.isEmpty)
    }

    @Test func theHandedOffFilesAndTheAppQueueStayBounded() throws {
        let defaults = try makeDefaults()
        let outbox = makeOutbox()
        let extensionSide = makeAnalytics(defaults: defaults, outbox: outbox)
        for _ in 0..<(Analytics.maxHandedOff + 5) {
            extensionSide.track(.appOpened())
            extensionSide.handOff()
        }
        #expect(files(in: outbox).count == Analytics.maxHandedOff)

        let app = makeAnalytics(defaults: defaults, outbox: outbox)
        for _ in 0..<150 { app.track(.appOpened()) }
        app.drainHandedOff()
        #expect(app.queue.count == Analytics.maxQueued)
        #expect(files(in: outbox).isEmpty)
    }

    @Test func theQueueKeepsTheNewest100() throws {
        let analytics = makeAnalytics(defaults: try makeDefaults())
        for index in 0..<150 { analytics.track(AnalyticsEvent("event", ["n": "\(index)"])) }
        #expect(analytics.queue.count == 100)
        #expect(analytics.queue.first?.properties["n"] == "50")
        #expect(analytics.queue.last?.properties["n"] == "149")
    }

    /// The app and the share extension share one answer, so a process that read "yes" earlier must stop when the
    /// other one says "no".
    @Test func anOptOutMadeElsewhereStopsTrackingAfterReloadAnswer() async throws {
        let sender = FakeSender()
        let defaults = try makeDefaults()
        let analytics = makeAnalytics(sender: sender, defaults: defaults)
        analytics.track(.appOpened())
        defaults.set(false, forKey: Analytics.optOutKey)
        analytics.reloadAnswer()
        #expect(!analytics.isEnabled)
        #expect(analytics.queue.isEmpty)
        analytics.track(.appOpened())
        await analytics.flush()
        #expect(analytics.queue.isEmpty)
        #expect(await sender.bodies.isEmpty)
    }

    @Test func aFailedSendKeepsTheBatchForTheNextFlush() async throws {
        let sender = FlakySender(failing: 1)
        let analytics = makeAnalytics(sender: sender, defaults: try makeDefaults())
        analytics.track(.editorOpened(.photos))
        analytics.track(.toolOpened(.redact))
        await analytics.flush()
        #expect(analytics.queue.count == 2)
        #expect(await sender.bodies.isEmpty)

        analytics.track(.appOpened())
        await analytics.flush()
        #expect(analytics.queue.isEmpty)
        let body = try #require(await sender.bodies.first)
        let root = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let batch = try #require(root["batch"] as? [[String: Any]])
        #expect(batch.map { $0["event"] as? String } == ["editor_opened", "tool_opened", "app_opened"])
        #expect(await sender.bodies.count == 1)
    }

    @Test func aFlushSendsOneBatchAndEmptiesTheQueue() async throws {
        let sender = FakeSender()
        let analytics = makeAnalytics(sender: sender, defaults: try makeDefaults())
        analytics.track(.editorOpened(.photos))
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

    /// An export answers "did the core loop work": did the picture leave with a backdrop or hidden boxes, and how
    /// long did the edit take. Only bands leave the device, never the exact count or time.
    @Test func anExportReportsWhatThePictureHadAsBandsOnly() {
        var document = RenderFixture.document(width: 40, height: 80, backdrop: Backdrop(), stripes: false)
        document.redactions = (0..<3).map { index in
            Redaction(rect: PixelRect(x: index * 10, y: 0, width: 8, height: 8), style: .blur)
        }
        #expect(
            AnalyticsEvent.exported(.copy, document: document, after: .seconds(22)).properties == [
                "method": "copy", "backdrop": "yes", "redactions": "2-5", "seconds": "15-30s",
            ])
        document.backdrop = nil
        document.redactions = []
        #expect(
            AnalyticsEvent.exported(.share, document: document, after: nil).properties == [
                "method": "share", "backdrop": "no", "redactions": "0",
            ])
    }

    /// An edit that closes with no export is the drop-off the funnel looks for.
    @Test func aClosedEditSaysWhetherItWasExported() {
        #expect(
            AnalyticsEvent.editorClosed(exports: 0, edited: true, after: .seconds(70)).properties == [
                "exports": "0", "edited": "yes", "seconds": "1-5m",
            ])
        let once = AnalyticsEvent.editorClosed(exports: 1, edited: false, after: .seconds(2))
        #expect(once.properties["exports"] == "1")
        let often = AnalyticsEvent.editorClosed(exports: 7, edited: true, after: .seconds(2))
        #expect(often.properties["exports"] == "2+")
    }

    @Test func aLookForPrivateDetailsReportsItsOutcomeAndBands() {
        #expect(
            AnalyticsEvent.privateScan(trigger: .open, outcome: .hidden, count: 3, took: .milliseconds(1400))
                .properties == ["trigger": "open", "outcome": "hidden", "count": "2-5", "duration": "1-2s"])
        #expect(
            AnalyticsEvent.privateScan(trigger: .wand, outcome: .none, count: 0, took: .milliseconds(300))
                .properties == ["trigger": "wand", "outcome": "none", "count": "0", "duration": "<1s"])
        #expect(
            AnalyticsEvent.privateScan(trigger: .open, outcome: .failed, count: 0, took: .seconds(12))
                .properties["duration"] == "10s+")
    }

    @Test(arguments: [(0, "<5s"), (5, "5-15s"), (15, "15-30s"), (30, "30-60s"), (60, "1-5m"), (300, "5m+")])
    func editTimeFallsIntoSixBands(seconds: Int, band: String) {
        #expect(AnalyticsEvent.secondsBucket(.seconds(seconds)) == band)
    }

    @Test func aFailedExportNamesItsCause() {
        #expect(
            AnalyticsEvent.exportFailed(.save, reason: .photosDenied).properties == [
                "method": "save", "reason": "photos_denied",
            ])
        #expect(AnalyticsEvent.exportFailed(.copy, reason: .redaction).properties["reason"] == "redaction")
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
