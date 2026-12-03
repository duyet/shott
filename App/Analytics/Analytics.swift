import Foundation
import Observation
import UIKit

/// Where an editor session began. Only this label is sent, never the image.
enum EditorSource: String, Sendable {
    case latest, photos, files, paste, recent
    /// An image handed over by the "Edit in Shott" shortcut or intent.
    case shortcut
    /// An image shared into the "Edit in Shott" share sheet action.
    case share
}

enum ExportMethod: String, Sendable {
    case copy, save, share
}

/// One anonymous event. Every property is a short label chosen in code. Nothing typed, recognized or read from an
/// image goes in here.
struct AnalyticsEvent: Equatable, Sendable {
    let name: String
    let properties: [String: String]
    let date: Date

    init(_ name: String, _ properties: [String: String] = [:], date: Date = .now) {
        self.name = name
        self.properties = properties
        self.date = date
    }

    static func appOpened() -> Self { Self("app_opened") }
    static func editorOpened(_ source: EditorSource) -> Self { Self("editor_opened", ["source": source.rawValue]) }
    static func toolOpened(_ tool: EditorTool) -> Self { Self("tool_opened", ["tool": tool.rawValue]) }
    static func redactionAdded(style: RedactStyle, scope: RedactScope) -> Self {
        Self("redaction_added", ["style": style.rawValue, "scope": scope.rawValue])
    }
    /// Only a coarse bucket of how many details were hidden, never what they were.
    static func privateDetailsHidden(count: Int) -> Self {
        Self("private_details_hidden", ["count": lineBucket(count)])
    }
    /// `kind` is solid, gradient or wallpaper.
    static func backdropChosen(kind: String) -> Self { Self("backdrop_chosen", ["kind": kind]) }
    static func exported(_ method: ExportMethod) -> Self { Self("exported", ["method": method.rawValue]) }
    /// Only a coarse bucket of the line count, never the text.
    static func textCopied(lineCount: Int) -> Self { Self("text_copied", ["lines": lineBucket(lineCount)]) }

    static func lineBucket(_ count: Int) -> String {
        switch count {
        case ..<2: "1"
        case 2...5: "2-5"
        case 6...20: "6-20"
        default: "21+"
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

/// Sends one encoded batch. A failure is dropped, so nothing here can throw.
protocol AnalyticsSender: Sendable {
    func send(_ body: Data) async
}

/// PostHog's capture API over plain URLSession. No SDK.
struct PostHogSender: AnalyticsSender {
    static let endpoint = URL(string: "https://us.i.posthog.com/batch/")!

    private let session: URLSession

    init(session: URLSession = URLSession(configuration: .ephemeral)) {
        self.session = session
    }

    func send(_ body: Data) async {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        _ = try? await session.data(for: request)
    }
}

/// Anonymous usage counts and crash reports. Off until the user says yes on Home's first-launch card, and switched
/// any time in Settings.
///
/// Events queue in memory (at most `maxQueued`, oldest dropped first) and go out in one batch every 30 seconds and when
/// the app goes to the background. A failed send is dropped. Turning the switch off clears the queue and stops
/// everything. It does nothing in UI tests and unit tests. The share extension reads the same opt-out and id from the App Group.
@Observable @MainActor
final class Analytics {
    static let optOutKey = "analyticsEnabled"
    static let distinctIDKey = "analyticsDistinctID"
    nonisolated static let projectKey = "phc_zDtvVmy8TQ257DSQ9kRm54s4bmUw8PvUnXCa9LhmhYNZ"
    nonisolated static let product = "shott"
    static let maxQueued = 100
    static let flushInterval: Duration = .seconds(30)

    static let shared = Analytics(isActive: !isDisabledByEnvironment)

    /// UI tests (`-uitest`) and unit tests hosted in the app.
    private static var isDisabledByEnvironment: Bool {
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
    @ObservationIgnored private let sender: any AnalyticsSender
    @ObservationIgnored private let context: AnalyticsContext
    @ObservationIgnored private let isActive: Bool
    @ObservationIgnored private var isFlushing = false
    @ObservationIgnored private var needsOpenEvent = true
    @ObservationIgnored private var timer: Task<Void, Never>?

    init(
        defaults: UserDefaults = SharedContainer.defaults, sender: any AnalyticsSender = PostHogSender(),
        context: AnalyticsContext = .current(), isActive: Bool = true
    ) {
        self.defaults = defaults
        self.sender = sender
        self.context = context
        self.isActive = isActive
        let answer = defaults.object(forKey: Self.optOutKey) as? Bool
        self.hasAnswered = answer != nil
        self.isEnabled = answer ?? false
    }

    /// Starts the 30 second flush. Call once at launch, in the app. The share extension has no timer and flushes when it closes.
    func start() {
        guard isActive, timer == nil else { return }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.flushInterval)
                await self?.flush()
            }
        }
    }

    /// Home asks once, on the first launch. Tests never see the question.
    var needsConsent: Bool { isActive && !hasAnswered }

    func track(_ event: AnalyticsEvent) {
        guard isActive, isEnabled else { return }
        queue.append(event)
        if queue.count > Self.maxQueued { queue.removeFirst(queue.count - Self.maxQueued) }
    }

    /// The switch in Settings. Off clears the queue and forgets the random id, so nothing already collected is sent.
    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        hasAnswered = true
        defaults.set(enabled, forKey: Self.optOutKey)
        if !enabled {
            queue.removeAll()
            defaults.removeObject(forKey: Self.distinctIDKey)
        }
    }

    /// One app_opened for the launch, and one each time the app comes back from the background.
    func appDidBecomeActive() {
        guard needsOpenEvent else { return }
        needsOpenEvent = false
        track(.appOpened())
    }

    func appDidEnterBackground() {
        needsOpenEvent = true
    }

    func flush() async {
        guard isActive, isEnabled, !isFlushing, !queue.isEmpty else { return }
        isFlushing = true
        defer { isFlushing = false }
        let batch = queue
        queue.removeAll()
        guard let body = try? Self.payload(batch, distinctID: distinctID, context: context) else { return }
        await sender.send(body)
    }

    /// A random id made on first use. It is linked to nothing and replaced after an opt-out.
    private var distinctID: String {
        if let id = defaults.string(forKey: Self.distinctIDKey) { return id }
        let id = UUID().uuidString
        defaults.set(id, forKey: Self.distinctIDKey)
        return id
    }

    /// PostHog's batch format. `$process_person_profile` false keeps events anonymous, with no person profile made.
    nonisolated static func payload(
        _ events: [AnalyticsEvent], distinctID: String, context: AnalyticsContext
    ) throws -> Data {
        let batch: [[String: Any]] = events.map { event in
            var properties: [String: Any] = event.properties
            properties["product"] = product
            properties["app_version"] = context.appVersion
            properties["build"] = context.build
            properties["os_version"] = context.osVersion
            properties["device"] = context.device
            properties["$lib"] = "shott-ios"
            properties["$process_person_profile"] = false
            properties["$geoip_disable"] = true
            return [
                "event": event.name,
                "distinct_id": distinctID,
                "timestamp": event.date.formatted(.iso8601),
                "properties": properties,
            ]
        }
        return try JSONSerialization.data(
            withJSONObject: ["api_key": projectKey, "batch": batch], options: [.sortedKeys])
    }
}
