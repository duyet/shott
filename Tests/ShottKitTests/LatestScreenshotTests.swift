import Foundation
import Testing
@testable import Shott

struct LatestScreenshotTests {
    @Test func screenshotIsNewWhenNothingWasOpenedYet() {
        #expect(LatestScreenshotDates.isNew(Date(), since: nil))
    }

    @Test func screenshotIsNewOnlyWhenTakenAfterTheLastOpenedOne() {
        let opened = Date(timeIntervalSince1970: 1_000)
        #expect(LatestScreenshotDates.isNew(opened.addingTimeInterval(1), since: opened))
        #expect(!LatestScreenshotDates.isNew(opened, since: opened))
        #expect(!LatestScreenshotDates.isNew(opened.addingTimeInterval(-1), since: opened))
    }

    @Test func noScreenshotIsNeverNew() {
        #expect(!LatestScreenshotDates.isNew(nil, since: nil))
    }

    @Test func deniedAccessExplainsAndLinksToSettings() {
        let issue = LatestScreenshotIssue.issue(access: .denied, foundScreenshot: false)
        #expect(issue == .denied)
        #expect(issue?.offersSettings == true)
    }

    @Test func limitedAccessWithoutAScreenshotLinksToSettings() {
        let issue = LatestScreenshotIssue.issue(access: .limited, foundScreenshot: false)
        #expect(issue == .limitedEmpty)
        #expect(issue?.offersSettings == true)
    }

    @Test func fullAccessWithoutAScreenshotDoesNotBlameSettings() {
        let issue = LatestScreenshotIssue.issue(access: .full, foundScreenshot: false)
        #expect(issue == .noScreenshot)
        #expect(issue?.offersSettings == false)
    }

    @Test func readableAccessWithAScreenshotHasNoIssue() {
        #expect(LatestScreenshotIssue.issue(access: .full, foundScreenshot: true) == nil)
        #expect(LatestScreenshotIssue.issue(access: .limited, foundScreenshot: true) == nil)
    }

    @Test func undeterminedAccessWaitsForThePrompt() {
        #expect(LatestScreenshotIssue.issue(access: .undetermined, foundScreenshot: false) == nil)
    }
}
