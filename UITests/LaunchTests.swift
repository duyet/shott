import XCTest

@MainActor
final class LaunchTests: XCTestCase {
    func testLaunchShowsTheWordmark() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["home.wordmark"].waitForExistence(timeout: 10))
    }
}
