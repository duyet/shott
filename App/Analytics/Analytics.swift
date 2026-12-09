import Foundation
import Observation
import UIKit

/// Where an editor session began. Only this label is sent, never the image.
enum EditorSource: String, Sendable {
    case photos, files, paste, recent
    /// An image handed over by the "Edit in Shott" shortcut or intent.
    case shortcut
    /// An image shared into the "Edit in Shott" share sheet action.
    case share
}

enum ExportMethod: String, Sendable {
    case copy, save, share
}

/// Why an export did not happen.
enum ExportFailure: String, Sendable {
    /// A redaction could not be burned in, so nothing left the app.
    case redaction
    /// The picture could not be made for another reason, such as a failed PNG encode.
    case render
    case photosDenied = "photos_denied"
    case saveFailed = "save_failed"
}

/// What started a look for private details: opening a new screenshot, or the wand.
enum ScanTrigger: String, Sendable {
    case open, wand
}

enum ScanOutcome: String, Sendable {
    case hidden, none, failed
}

/// What a new mark is: a pen or marker line, an arrow or a text note.
enum MarkKind: String, Sendable {
    case pen, marker, arrow, note

    init(_ kind: StrokeKind) {
        switch kind {
        case .pen: self = .pen
        case .marker: self = .marker
        }
    }
}

/// Where a new mark starts: on the screenshot, or on the backdrop around it.
enum MarkPlace: String, Sendable {
    case image, backdrop
}

/// One anonymous event. Every property is a short label chosen in code. Nothing typed, recognized or read from an
/// image goes in here.
struct AnalyticsEvent: Equatable, Sendable, Codable {
    /// Every event the app sends, as PostHog and GA4 name it.
    enum Name: String, CaseIterable, Codable, Sendable {
        case appOpened = "app_opened"
        case editorOpened = "editor_opened"
        case toolOpened = "tool_opened"
        case redactionAdded = "redaction_added"
        case privateScan = "private_scan"
        case backdropChosen = "backdrop_chosen"
        case exported
        case exportFailed = "export_failed"
        case openFailed = "open_failed"
        case previewFailed = "preview_failed"
        case editorClosed = "editor_closed"
        case textCopied = "text_copied"
        case crashReported = "crash_reported"
        case markAdded = "mark_added"
    }

    let name: Name
    let properties: [String: String]
    let date: Date

    init(_ name: Name, _ properties: [String: String] = [:], date: Date = .now) {
        self.name = name
        self.properties = properties
        self.date = date
    }

    static func appOpened() -> Self { Self(.appOpened) }
    static func editorOpened(_ source: EditorSource) -> Self { Self(.editorOpened, ["source": source.rawValue]) }
    static func toolOpened(_ tool: EditorTool) -> Self { Self(.toolOpened, ["tool": tool.rawValue]) }
    static func redactionAdded(style: RedactStyle, scope: RedactScope) -> Self {
        Self(.redactionAdded, ["style": style.rawValue, "scope": scope.rawValue])
    }
    /// A line, an arrow or a note was added, and whether it starts on the screenshot or on the backdrop.
    static func markAdded(_ kind: MarkKind, place: MarkPlace) -> Self {
        Self(.markAdded, ["kind": kind.rawValue, "place": place.rawValue])
    }
    /// One look for private details: what started it, how it ended, a coarse bucket of how many details were hidden
    /// (never what they were) and a band for how long Vision took.
    static func privateScan(trigger: ScanTrigger, outcome: ScanOutcome, count: Int, took: Duration) -> Self {
        Self(
            .privateScan,
            [
                "trigger": trigger.rawValue, "outcome": outcome.rawValue, "count": countBucket(count),
                "duration": scanBucket(took),
            ])
    }
    /// `kind` is solid, gradient or wallpaper.
    static func backdropChosen(kind: String) -> Self { Self(.backdropChosen, ["kind": kind]) }
    /// The end of the core loop. It says whether the picture left with a backdrop, a bucket for its hidden boxes and
    /// a band for the time since the editor opened (none for a share from Home, where no editor was open). Nothing
    /// of the picture itself.
    /// `taps` is how many steps the loop took since the editor opened or the last export, the export included.
    static func exported(
        _ method: ExportMethod, document: ShotDocument, after elapsed: Duration?, taps: Int? = nil
    ) -> Self {
        var properties = [
            "method": method.rawValue, "backdrop": document.backdrop == nil ? "no" : "yes",
            "redactions": countBucket(document.images.map(\.redactions.count).reduce(0, +)),
        ]
        if let elapsed { properties["seconds"] = secondsBucket(elapsed) }
        if let taps { properties["taps"] = tapBucket(taps) }
        return Self(.exported, properties)
    }
    static func exportFailed(_ method: ExportMethod, reason: ExportFailure) -> Self {
        Self(.exportFailed, ["method": method.rawValue, "reason": reason.rawValue])
    }
    /// An image or a Recent edit could not be opened, by where it came from. A failed open is where a user gives up
    /// before the editor.
    static func openFailed(_ source: EditorSource) -> Self { Self(.openFailed, ["source": source.rawValue]) }
    /// The preview could not be rendered. Sent at most once per edit.
    static func previewFailed() -> Self { Self(.previewFailed) }
    /// How an edit ended. One with no export is where the user dropped off.
    /// `taps` is how many steps the last loop had taken when the editor closed.
    static func editorClosed(exports: Int, edited: Bool, after elapsed: Duration, taps: Int? = nil) -> Self {
        var properties = [
            "exports": exports > 1 ? "2+" : String(max(exports, 0)), "edited": edited ? "yes" : "no",
            "seconds": secondsBucket(elapsed),
        ]
        if let taps { properties["taps"] = tapBucket(taps) }
        return Self(.editorClosed, properties)
    }
    /// Only a coarse bucket of the line count, never the text.
    static func textCopied(lineCount: Int) -> Self { Self(.textCopied, ["lines": lineBucket(lineCount)]) }

    static func lineBucket(_ count: Int) -> String {
        switch count {
        case ..<2: "1"
        case 2...5: "2-5"
        case 6...20: "6-20"
        default: "21+"
        }
    }

    /// Steps in a loop, one by one up to the core loop's five, then a bucket.
    static func tapBucket(_ taps: Int) -> String {
        switch taps {
        case ..<1: "0"
        case 1...5: String(taps)
        default: "6+"
        }
    }

    static func countBucket(_ count: Int) -> String {
        count <= 0 ? "0" : lineBucket(count)
    }

    /// How long an edit took, as a band.
    static func secondsBucket(_ elapsed: Duration) -> String {
        switch elapsed.components.seconds {
        case ..<5: "<5s"
        case 5..<15: "5-15s"
        case 15..<30: "15-30s"
        case 30..<60: "30-60s"
        case 60..<300: "1-5m"
        default: "5m+"
        }
    }

    /// How long a look for private details took, as a band.
    static func scanBucket(_ elapsed: Duration) -> String {
        switch elapsed.components.seconds {
        case ..<1: "<1s"
        case 1..<2: "1-2s"
        case 2..<5: "2-5s"
        case 5..<10: "5-10s"
        default: "10s+"
        }
    }
}

/// What every event carries. None of it identifies a person.
struct AnalyticsContext: Equatable, Sendable {
    var appVersion: String
    var build: String
    var osVersion: String
    var device: String

    @MainActor static func current() -> Self {
        let info = Bundle.main.infoDictionary
        let device =
            switch UIDevice.current.userInterfaceIdiom {
            case .phone: "iPhone"
            case .pad: "iPad"
            default: "other"
            }
        return Self(
            appVersion: info?["CFBundleShortVersionString"] as? String ?? "unknown",
            build: info?["CFBundleVersion"] as? String ?? "unknown",
            osVersion: UIDevice.current.systemVersion,
            device: device)
    }
}

/// Where events go once the user says yes: PostHog (`PostHogAnalytics`) and GA4 (`GoogleAnalytics`), both SDKs in the
/// app only. The share extension has none.
@MainActor protocol AnalyticsDestination: AnyObject {
    /// Follows the user's answer, from launch and on every change. Nothing is sent while it is false, and a change to
    /// false forgets the SDK's anonymous id.
    func setCollectionEnabled(_ enabled: Bool)
    func log(_ event: AnalyticsEvent)
}

/// Anonymous usage counts and crash reports. Off until the user says yes on Home's first-launch card, and switched
/// any time in Settings.
///
/// In the app each event goes straight to the destinations, whose SDKs batch and send it. With no destination (the
/// share extension, and tests) events wait in `queue`, at most `maxQueued`, oldest dropped first. The share extension
/// never sends: when it closes it writes its queue to a file in the App Group (`handOff`), and the app passes that
/// file's events on when it comes to the front (`drainHandedOff`), so the share sheet never waits for the network.
/// Turning the switch off clears the queue and stops every destination. It does nothing in UI tests and unit tests.
@Observable @MainActor
final class Analytics {
    static let optOutKey = "analyticsEnabled"
    /// Bumped whenever the recipients of the data change. 1 was PostHog alone (no version stored), 2 adds Google
    /// Analytics for Firebase.
    static let consentVersion = 2
    nonisolated static let product = "shott"
    static let maxQueued = 100
    /// Files the extension may leave unread in the App Group. A write beyond this is dropped.
    static let maxHandedOff = 20

    static let shared = Analytics(isActive: !isDisabledByEnvironment)

    /// UI tests (`-uitest`) and unit tests hosted in the app.
    static var isDisabledByEnvironment: Bool {
        let info = ProcessInfo.processInfo
        return info.arguments.contains("-uitest")
            || info.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    private(set) var isEnabled: Bool
    /// Whether the user has answered the first-launch question. Until then nothing is collected (Guideline 5.1.1(ii)).
    private(set) var hasAnswered: Bool

    @ObservationIgnored private(set) var queue: [AnalyticsEvent] = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let isActive: Bool
    @ObservationIgnored private let outbox: URL
    @ObservationIgnored private var needsOpenEvent = true
    @ObservationIgnored private var destinations: [any AnalyticsDestination] = []

    init(
        defaults: UserDefaults = SharedContainer.defaults, isActive: Bool = true,
        outbox: URL = SharedContainer.directory.appending(path: "AnalyticsOutbox", directoryHint: .isDirectory)
    ) {
        self.defaults = defaults
        self.isActive = isActive
        self.outbox = outbox
        let answer = Self.storedAnswer(in: defaults)
        self.hasAnswered = answer != nil
        self.isEnabled = answer ?? false
    }

    /// The user's answer, or nil when there is none that counts. A yes given under an older consent version (or none)
    /// was not given for every recipient, so it is nil: Home asks again and nothing is sent until then. A no stays a
    /// no, whatever its version, because it needs no new permission.
    static func storedAnswer(in defaults: UserDefaults) -> Bool? {
        guard let answer = defaults.object(forKey: optOutKey) as? Bool else { return nil }
        guard answer else { return false }
        return defaults.integer(forKey: SettingKey.analyticsConsentVersion) >= consentVersion ? true : nil
    }

    /// Sends every event from now on to `destination`, under the user's answer. Call once per destination at launch.
    func attach(_ destination: any AnalyticsDestination) {
        guard isActive else { return }
        destinations.append(destination)
        destination.setCollectionEnabled(isEnabled)
    }

    /// UI tests launch with `-show-consent` to capture the card. Nothing is sent: `track` still needs `isActive`.
    nonisolated static var showsConsentForCapture: Bool {
        ProcessInfo.processInfo.arguments.contains("-show-consent")
    }

    /// Home asks once, on the first launch. Tests never see the question, unless they ask for the card.
    var needsConsent: Bool { (isActive || Self.showsConsentForCapture) && !hasAnswered }

    func track(_ event: AnalyticsEvent) {
        if SharedContainer.isExtension { reloadAnswer() }
        guard isActive, isEnabled else { return }
        deliver([event])
    }

    /// Reads the answer again, because the app and the share extension share it and either can change it while the
    /// other process is alive. An answer that is now off drops what is queued.
    func reloadAnswer() {
        let answer = Self.storedAnswer(in: defaults)
        hasAnswered = answer != nil
        isEnabled = answer ?? false
        if !isEnabled { queue.removeAll() }
        for destination in destinations { destination.setCollectionEnabled(isEnabled) }
    }

    /// The switch in Settings. Off clears the queue and stops every destination, which forgets its anonymous id.
    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        hasAnswered = true
        defaults.set(enabled, forKey: Self.optOutKey)
        defaults.set(Self.consentVersion, forKey: SettingKey.analyticsConsentVersion)
        if !enabled { queue.removeAll() }
        for destination in destinations { destination.setCollectionEnabled(enabled) }
    }

    /// Writes what the share extension has queued to a file in the App Group and empties the queue, so closing the
    /// sheet needs no network. Only an opted-in process has events to write. A file that cannot be written is dropped,
    /// and so is any write past `maxHandedOff` unread files.
    func handOff() {
        reloadAnswer()
        guard isActive, isEnabled, !queue.isEmpty else { return }
        let events = queue
        queue.removeAll()
        let files = FileManager.default
        guard (try? files.contentsOfDirectory(atPath: outbox.path))?.count ?? 0 < Self.maxHandedOff else { return }
        guard let data = try? JSONEncoder().encode(events) else { return }
        let name = "\(Int(Date.now.timeIntervalSince1970 * 1000))-\(UUID().uuidString).json"
        try? files.createDirectory(at: outbox, withIntermediateDirectories: true)
        try? data.write(to: outbox.appending(path: name), options: .atomic)
    }

    /// Passes on the events the share extension left in the App Group and deletes the files. Under the same consent as
    /// `track`: with the answer off, the files are deleted and nothing is sent.
    func drainHandedOff() {
        guard isActive else { return }
        reloadAnswer()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: outbox.path)) ?? []
        for name in names.sorted() where name.hasSuffix(".json") {
            let url = outbox.appending(path: name)
            defer { try? FileManager.default.removeItem(at: url) }
            guard isEnabled, let data = try? Data(contentsOf: url),
                let events = try? JSONDecoder().decode([AnalyticsEvent].self, from: data)
            else { continue }
            deliver(events)
        }
    }

    /// One app_opened for the launch, and one each time the app comes back from the background. It also passes on what
    /// the share extension handed off.
    func appDidBecomeActive() {
        drainHandedOff()
        guard needsOpenEvent else { return }
        needsOpenEvent = false
        track(.appOpened())
    }

    func appDidEnterBackground() {
        needsOpenEvent = true
    }

    private func deliver(_ events: [AnalyticsEvent]) {
        guard destinations.isEmpty else {
            for event in events {
                for destination in destinations { destination.log(event) }
            }
            return
        }
        queue.append(contentsOf: events)
        if queue.count > Self.maxQueued { queue.removeFirst(queue.count - Self.maxQueued) }
    }
}
