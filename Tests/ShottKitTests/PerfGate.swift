import Foundation
import Testing

extension Trait where Self == ConditionTrait {
    /// For the perf tests that only print numbers, or compare an old way that no longer ships: they take minutes, so
    /// they run only when `SHOTT_PERF` is 1. xcodebuild hands the test runner only variables that start with
    /// `TEST_RUNNER_`, so CI sets `TEST_RUNNER_SHOTT_PERF=1` (`gh workflow run ci.yml -f perf=true`).
    static var perfRun: Self {
        .enabled(
            if: ProcessInfo.processInfo.environment["SHOTT_PERF"] == "1",
            "Runs only with SHOTT_PERF=1 (gh workflow run ci.yml -f perf=true)")
    }
}
