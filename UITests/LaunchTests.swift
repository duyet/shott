import XCTest

@MainActor
final class LaunchTests: XCTestCase {
    func testLaunchShowsTitle() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Shott"].waitForExistence(timeout: 10))
    }
}
