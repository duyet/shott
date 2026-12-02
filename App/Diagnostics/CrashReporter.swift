import Foundation
import MetricKit

/// Turns MetricKit crash diagnostics into crash_reported events. iOS delivers them on a later launch, so the report
/// reaches Analytics, which drops it when the user has opted out.
final class CrashReporter: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = CrashReporter()

    func start() {
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let events = payloads.flatMap { $0.crashDiagnostics ?? [] }.map { Self.event(for: $0) }
        guard !events.isEmpty else { return }
        Task { @MainActor in
            for event in events { Analytics.shared.track(event) }
        }
    }

    private static func event(for crash: MXCrashDiagnostic) -> AnalyticsEvent {
        var properties = ["crashed_app_version": crash.applicationVersion]
        if let type = crash.exceptionType { properties["exception_type"] = type.stringValue }
        if let signal = crash.signal { properties["signal"] = signal.stringValue }
        if let reason = crash.terminationReason { properties["termination_reason"] = reason }
        if let binary = topBinaryName(in: crash.callStackTree.jsonRepresentation()) {
            properties["top_binary"] = binary
        }
        return AnalyticsEvent("crash_reported", properties)
    }

    /// The binary name of the innermost frame of the crashed thread's stack. No symbols, no addresses.
    static func topBinaryName(in json: Data) -> String? {
        guard
            let tree = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
            let stacks = tree["callStacks"] as? [[String: Any]]
        else { return nil }
        let stack = stacks.first { $0["threadAttributed"] as? Bool == true } ?? stacks.first
        var frame = (stack?["callStackRootFrames"] as? [[String: Any]])?.first
        var name = frame?["binaryName"] as? String
        while let next = (frame?["subFrames"] as? [[String: Any]])?.first {
            frame = next
            name = next["binaryName"] as? String ?? name
        }
        return name
    }
}
