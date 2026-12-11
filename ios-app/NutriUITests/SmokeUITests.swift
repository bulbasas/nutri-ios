import XCTest

/// The app opens in every language and stays open. The screenshots are kept in the test report.
/// Signed out on purpose: these tests have no account and touch no server data.
final class SmokeUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testOpensInEnglish() { open("en") }
    @MainActor func testOpensInRussian() { open("ru") }
    @MainActor func testOpensInLithuanian() { open("lt") }

    @MainActor private func open(_ language: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language]
        app.launch()
        XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 20), "no button on the first screen")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "start-\(language)"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertEqual(app.state, .runningForeground)
    }
}
