import Foundation
import Testing
@testable import Shott

@MainActor
final class FakeDestination: AnalyticsDestination {
    private(set) var collection: [Bool] = []
    private(set) var logged: [AnalyticsEvent.Name] = []

    func setCollectionEnabled(_ enabled: Bool) { collection.append(enabled) }
    func log(_ event: AnalyticsEvent) { logged.append(event.name) }
}

@MainActor
struct AnalyticsTests {
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "AnalyticsTests.\(UUID().uuidString)"))
    }

    /// An instance the user has already said yes to, unless `answered` is false.
    private func makeAnalytics(
        defaults: UserDefaults, isActive: Bool = true, answered: Bool = true, outbox: URL? = nil,
        destination: FakeDestination? = nil
    ) -> Analytics {
        if answered, defaults.object(forKey: Analytics.optOutKey) == nil {
            defaults.set(true, forKey: Analytics.optOutKey)
            defaults.set(Analytics.consentVersion, forKey: SettingKey.analyticsConsentVersion)
        }
        let analytics = Analytics(defaults: defaults, isActive: isActive, outbox: outbox ?? makeOutbox())
        if let destination { analytics.attach(destination) }
        return analytics
    }

    private func makeOutbox() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "AnalyticsOutbox-\(UUID().uuidString)")
    }

    private func files(in outbox: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: outbox.path)) ?? []
    }

    @Test func optingOutClearsTheQueue() throws {
        let analytics = makeAnalytics(defaults: try makeDefaults())
        analytics.track(.appOpened())
        analytics.track(.toolOpened(.crop))
        #expect(analytics.queue.count == 2)

        analytics.setEnabled(false)
        #expect(analytics.queue.isEmpty)
        analytics.track(.appOpened())
        #expect(analytics.queue.isEmpty)
    }

    /// PostHog and GA4 must send nothing before a yes and stop on a no.
    @Test func theDestinationsFollowTheAnswer() throws {
        let destination = FakeDestination()
        let analytics = makeAnalytics(defaults: try makeDefaults(), answered: false, destination: destination)
        #expect(destination.collection == [false])
        analytics.track(.appOpened())
        #expect(destination.logged.isEmpty)

        analytics.setEnabled(true)
        analytics.track(.toolOpened(.crop))
        #expect(destination.collection.last == true)
        #expect(destination.logged == [.toolOpened])
        #expect(analytics.queue.isEmpty)

        analytics.setEnabled(false)
        analytics.track(.appOpened())
        #expect(destination.collection.last == false)
        #expect(destination.logged == [.toolOpened])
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

    /// A yes from 0.1.22 or earlier named PostHog only. It must not switch Google Analytics on: Home asks again, and
    /// neither destination gets anything until the new answer.
    @Test func anOldYesWithNoVersionAsksAgainAndSendsNothing() throws {
        let defaults = try makeDefaults()
        defaults.set(true, forKey: Analytics.optOutKey)
        let destination = FakeDestination()
        let analytics = makeAnalytics(defaults: defaults, answered: false, destination: destination)
        #expect(analytics.needsConsent)
        #expect(!analytics.isEnabled)
        #expect(destination.collection == [false])
        analytics.track(.appOpened())
        #expect(destination.logged.isEmpty)
        #expect(analytics.queue.isEmpty)

        defaults.set(1, forKey: SettingKey.analyticsConsentVersion)
        analytics.reloadAnswer()
        #expect(analytics.needsConsent, "A yes under an older version still counts as unanswered")
    }

    @Test func aNewYesEnablesBothDestinationsAndIsStoredWithTheVersion() throws {
        let defaults = try makeDefaults()
        defaults.set(true, forKey: Analytics.optOutKey)
        let posthog = FakeDestination()
        let google = FakeDestination()
        let analytics = makeAnalytics(defaults: defaults, answered: false, destination: posthog)
        analytics.attach(google)

        analytics.setEnabled(true)
        #expect(!analytics.needsConsent)
        #expect(posthog.collection.last == true)
        #expect(google.collection.last == true)
        analytics.track(.appOpened())
        #expect(posthog.logged == [.appOpened])
        #expect(google.logged == [.appOpened])
        #expect(defaults.integer(forKey: SettingKey.analyticsConsentVersion) == Analytics.consentVersion)
        #expect(makeAnalytics(defaults: defaults, answered: false).isEnabled, "The new yes survives a relaunch")
    }

    /// A no needs no new permission, so those users are not asked again.
    @Test func anOldNoStaysNo() throws {
        let defaults = try makeDefaults()
        defaults.set(false, forKey: Analytics.optOutKey)
        let destination = FakeDestination()
        let analytics = makeAnalytics(defaults: defaults, answered: false, destination: destination)
        #expect(!analytics.needsConsent)
        #expect(!analytics.isEnabled)
        analytics.track(.appOpened())
        #expect(destination.logged.isEmpty)
    }

    /// The share extension reads the answer the same way, and a yes it finds with no version sends and hands off
    /// nothing.
    @Test func anOldYesHandsOffNothingFromTheExtension() throws {
        let defaults = try makeDefaults()
        defaults.set(true, forKey: Analytics.optOutKey)
        let outbox = makeOutbox()
        let analytics = makeAnalytics(defaults: defaults, answered: false, outbox: outbox)
        analytics.track(.appOpened())
        analytics.handOff()
        #expect(files(in: outbox).isEmpty)
    }

    /// Removing the stored answer (a reset, or UI tests wiping the domain) asks again, even with a version left over.
    @Test func resettingTheAnswerAsksAgain() throws {
        let defaults = try makeDefaults()
        let analytics = makeAnalytics(defaults: defaults)
        #expect(!analytics.needsConsent)
        defaults.removeObject(forKey: Analytics.optOutKey)
        analytics.reloadAnswer()
        #expect(analytics.needsConsent)
        #expect(!analytics.isEnabled)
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
        #expect(analytics.queue.map(\.name) == [.openFailed])
        #expect(analytics.queue.first?.properties == ["source": "paste"])
    }

    /// The share sheet must not wait for the network: the extension writes its events to a file and the app sends them.
    @Test func eventsQueuedInTheExtensionAreSentByTheApp() throws {
        let defaults = try makeDefaults()
        let outbox = makeOutbox()
        let extensionSide = makeAnalytics(defaults: defaults, outbox: outbox)
        extensionSide.track(.editorOpened(.share))
        extensionSide.track(.toolOpened(.redact))
        extensionSide.handOff()
        #expect(extensionSide.queue.isEmpty)
        #expect(files(in: outbox).count == 1)

        let destination = FakeDestination()
        let app = makeAnalytics(defaults: defaults, outbox: outbox, destination: destination)
        app.appDidBecomeActive()
        #expect(destination.logged == [.editorOpened, .toolOpened, .appOpened])
        #expect(app.queue.isEmpty)
        #expect(files(in: outbox).isEmpty)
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
    @Test func handedOffEventsAreDroppedWhenTheAnswerTurnedOff() throws {
        let defaults = try makeDefaults()
        let outbox = makeOutbox()
        let extensionSide = makeAnalytics(defaults: defaults, outbox: outbox)
        extensionSide.track(.editorOpened(.share))
        extensionSide.handOff()
        #expect(files(in: outbox).count == 1)

        let destination = FakeDestination()
        let app = makeAnalytics(defaults: defaults, outbox: outbox, destination: destination)
        defaults.set(false, forKey: Analytics.optOutKey)
        app.drainHandedOff()
        #expect(app.queue.isEmpty)
        #expect(files(in: outbox).isEmpty)
        #expect(destination.logged.isEmpty)
        #expect(destination.collection.last == false)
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
        for index in 0..<150 { analytics.track(AnalyticsEvent(.appOpened, ["n": "\(index)"])) }
        #expect(analytics.queue.count == 100)
        #expect(analytics.queue.first?.properties["n"] == "50")
        #expect(analytics.queue.last?.properties["n"] == "149")
    }

    /// The app and the share extension share one answer, so a process that read "yes" earlier must stop when the
    /// other one says "no".
    @Test func anOptOutMadeElsewhereStopsTrackingAfterReloadAnswer() throws {
        let destination = FakeDestination()
        let defaults = try makeDefaults()
        let analytics = makeAnalytics(defaults: defaults, destination: destination)
        #expect(destination.collection == [true])
        analytics.track(.appOpened())
        defaults.set(false, forKey: Analytics.optOutKey)
        analytics.reloadAnswer()
        #expect(!analytics.isEnabled)
        #expect(destination.collection.last == false)
        analytics.track(.appOpened())
        #expect(destination.logged == [.appOpened])
    }

    @Test func nothingIsSentWhenInactive() throws {
        let destination = FakeDestination()
        let analytics = makeAnalytics(defaults: try makeDefaults(), isActive: false, destination: destination)
        analytics.track(.appOpened())
        #expect(analytics.queue.isEmpty)
        #expect(destination.logged.isEmpty)
        #expect(destination.collection.isEmpty)
    }

    @Test func appOpenedFiresOncePerForeground() throws {
        let analytics = makeAnalytics(defaults: try makeDefaults())
        analytics.appDidBecomeActive()
        analytics.appDidBecomeActive()
        #expect(analytics.queue.map(\.name) == [.appOpened])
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
        document.activeImage.redactions = (0..<3).map { index in
            Redaction(rect: PixelRect(x: index * 10, y: 0, width: 8, height: 8), style: .blur)
        }
        #expect(
            AnalyticsEvent.exported(.copy, document: document, after: .seconds(22)).properties == [
                "method": "copy", "backdrop": "yes", "redactions": "2-5", "seconds": "15-30s",
            ])
        document.backdrop = nil
        document.activeImage.redactions = []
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
