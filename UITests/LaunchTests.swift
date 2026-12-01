import XCTest

@MainActor
final class LaunchTests: XCTestCase {
    func testLaunchShowsTheMark() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["home.mark"].waitForExistence(timeout: 10))
    }
}
