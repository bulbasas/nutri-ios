import XCTest

/// The app with the demo data (Nutri/App/Demo): no server, no account, the clock stands at the evening of 10 December 2026.
/// The screenshots are kept in the test report, one per screen, language and look.
///
/// A screen takes about nine seconds, and the whole run on CI has to stay under 25 minutes. So the screens are shot once, in Russian, the main ones
/// also in the dark and with large text, and those with the longest words in Lithuanian. The three ways through the app are in English.
final class ScreenUITests: XCTestCase {
    /// The values of `DemoScreen`, but for "scan" (no camera in the simulator) and "diary-refused" (it is behind "rejected").
    private static let screens = [
        "sign-in", "consent", "update", "diary", "diary-empty", "diary-begin", "diary-yesterday", "diary-signs", "diary-plans", "diary-lunch", "diary-offline", "day-details",
        "diary-dish", "calendar", "entry", "entry-dish", "rejected",
        "add", "scan-product", "recipes", "recipe", "recipe-facts", "progress", "progress-body", "profile",
    ]
    /// Those that open over another screen and take longer.
    private static let sheets = [
        "add-search", "add-phrase", "add-label", "add-quick", "add-food", "recipe-editor", "profile-targets", "profile-health", "profile-connections", "profile-sign-in",
        "profile-deletion", "nutrients", "food-card", "gaps",
    ]
    private static let main = ["sign-in", "consent", "diary", "add", "recipe", "progress", "profile"]

    @MainActor func testScreensInRussian() { shootAll(Self.screens) }
    @MainActor func testSheetsInRussian() { shootAll(Self.sheets + ["widgets"], settling: 2) }
    @MainActor func testMainScreensInTheDark() { shootAll(Self.main, look: "dark", ["-UITestDark"]) }
    /// `accessibility3`. The card of the first day has fields that must not be cut; the title of another day shares the bar with "Today".
    @MainActor func testMainScreensWithLargeText() {
        shootAll(Self.main + ["diary-begin", "diary-yesterday"], look: "large", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
    }
    @MainActor func testLongestWordsInLithuanian() { shootAll(["consent", "diary", "diary-begin", "diary-signs", "add", "profile"], "lt", locale: "lt_LT") }

    @MainActor func testSignInConsentDiary() {
        continueAfterFailure = false
        let app = open("sign-in")
        press(app.buttons["email"])

        let email = app.textFields["email-field"], password = app.secureTextFields["password-field"]
        press(email)
        email.typeText("anna@example.com")
        press(password)
        password.typeText("a long password\n")
        let go = app.buttons["continue"]
        XCTAssertTrue(go.waitForExistence(timeout: 10), "no consent after the sign-in")
        // iOS may offer to save the password, a few seconds later and over the whole screen.
        let notNow = app.buttons["Not Now"]
        if notNow.waitForExistence(timeout: 12) {
            notNow.tap()
            XCTAssertTrue(notNow.waitForNonExistence(timeout: 5))
        }
        for mark in ["adult", "terms", "health"] {
            XCTAssertFalse(go.isEnabled, "the consent needs all the marks")
            turnOn(app.switches[mark])
        }
        press(go)
        XCTAssertTrue(app.buttons["day-head"].waitForExistence(timeout: 10), "no diary after the consent")
        shoot(app, "flow-diary")
    }

    @MainActor func testLogsAndOpensAnEntry() {
        continueAfterFailure = false
        let app = open("diary-empty")
        XCTAssertTrue(app.buttons["day-head"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["entry"].exists, "the day must be empty")
        let again = app.buttons["repeat"].firstMatch
        XCTAssertTrue(reveal(again, in: app), "no meal to repeat")
        again.tap()
        let entry = app.buttons["entry"].firstMatch
        XCTAssertTrue(reveal(entry, in: app), "breakfast was not logged")
        shoot(app, "flow-logged")
        entry.tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 10), "the entry did not open")
    }

    /// The way of every day: look for a food, say how much, log it; then change one's mind twice.
    @MainActor func testLogsDeletesAndTakesBack() {
        continueAfterFailure = false
        // "Undo" waits for the slow hands of a test.
        let app = open("diary-empty", ["-UITestSlow"])
        let find = app.buttons["find"]
        XCTAssertTrue(reveal(find, in: app), "no way to the search")
        find.tap()
        let search = app.searchFields.firstMatch
        press(search)
        search.typeText("salmon")
        press(app.buttons.matching(identifier: "food").matching(Self.says("salmon")).firstMatch)

        let amount = app.textFields["amount"]
        press(amount)
        // Whatever amount is offered and wherever the cursor is.
        amount.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))
        XCTAssertFalse(app.buttons["log"].isEnabled, "nothing to log without an amount")
        amount.typeText("123")
        shoot(app, "flow-amount")
        press(app.buttons["log"])

        let entry = app.buttons.matching(identifier: "entry").matching(Self.says("123")).firstMatch
        XCTAssertTrue(reveal(entry, in: app), "the entry is not in the diary")
        shoot(app, "flow-in-the-diary")
        entry.tap()
        let delete = app.buttons["delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10), "the entry did not open")
        if !delete.isHittable { app.swipeUp() }
        delete.tap()
        XCTAssertTrue(entry.waitForNonExistence(timeout: 10), "the entry is still there")
        shoot(app, "flow-deleted")
        press(app.buttons["undo"])
        XCTAssertTrue(reveal(entry, in: app), "the entry did not come back")
    }

    /// From the card of "Today" to the whole list: a nutrient opens to show its foods, and the same list is there for a week.
    @MainActor func testOpensTheVitamins() {
        continueAfterFailure = false
        let app = open("diary")
        XCTAssertTrue(app.buttons["day-head"].waitForExistence(timeout: 15))
        let card = app.buttons["vitamins"]
        // A list makes only the rows that are seen.
        for _ in 0..<4 where !card.waitForExistence(timeout: 3) { app.swipeUp() }
        press(card)
        let head = app.descendants(matching: .any)["nutrients-head"]
        XCTAssertTrue(head.waitForExistence(timeout: 10), "the list did not open")
        press(app.buttons["nutrient"].firstMatch)
        shoot(app, "flow-nutrients")
        press(app.buttons["7 days"])
        XCTAssertTrue(head.waitForExistence(timeout: 10), "no average of the week")
        shoot(app, "flow-nutrients-week")
    }
    /// A dish in the journal: the line of its ingredients opens them, a tap on one shows its vitamins; the row above still opens the entry,
    /// where the ingredients follow the weight.
    @MainActor func testOpensADish() {
        continueAfterFailure = false
        let app = open("diary-lunch")
        let fold = app.buttons["dish-parts"]
        XCTAssertTrue(reveal(fold, in: app), "no dish in the lunch")
        XCTAssertEqual(fold.value as? String, "collapsed")
        fold.tap()
        let part = app.buttons["dish-part"].firstMatch
        XCTAssertTrue(part.waitForExistence(timeout: 5), "the ingredients did not open")
        XCTAssertEqual(fold.value as? String, "expanded")
        XCTAssertEqual(app.buttons.matching(identifier: "dish-part").count, 3)
        XCTAssertGreaterThanOrEqual(fold.frame.height, 44, "the line is too small to tap")
        part.tap()
        XCTAssertTrue(app.descendants(matching: .any)["dish-part-facts"].waitForExistence(timeout: 10), "the vitamins of the ingredient did not open")
        shoot(app, "flow-dish")
        let row = app.buttons.matching(identifier: "entry").matching(Self.says("chicken patty")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "the row of the dish is gone")
        // On its name, as a finger does: the point XCTest picks for a row with "≈" was its sign, which only explains itself in a bubble.
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        XCTAssertTrue(app.descendants(matching: .any)["dish-sheet-parts"].waitForExistence(timeout: 10), "the sheet of the dish has no ingredients")
        let amount = app.textFields["amount"]
        press(amount)
        amount.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "160")
        shoot(app, "flow-dish-weight")
    }
    /// A day back and forth: the arrows at the top and a swipe on the card. Forward stops at tomorrow, as the calendar; "Today" comes back.
    @MainActor func testTurnsTheDays() {
        continueAfterFailure = false
        let app = open("diary")
        let head = app.buttons["day-head"], title = app.navigationBars.staticTexts
        XCTAssertTrue(head.waitForExistence(timeout: 15))
        press(app.buttons["day-before"])
        XCTAssertTrue(title["Yesterday"].waitForExistence(timeout: 5), "the arrow did not open yesterday")
        head.swipeRight()
        XCTAssertTrue(title["Yesterday"].waitForNonExistence(timeout: 5), "the swipe on the card did not turn the day")
        XCTAssertFalse(app.buttons["Done"].waitForExistence(timeout: 2), "the swipe has opened the day in detail")
        shoot(app, "flow-day-before")
        press(app.buttons["today"])
        XCTAssertTrue(title["Today"].waitForExistence(timeout: 5), "no way back to today")
        XCTAssertTrue(app.buttons["today"].waitForNonExistence(timeout: 5))
        head.swipeLeft()
        XCTAssertTrue(title["Tomorrow"].waitForExistence(timeout: 10), "the swipe did not open tomorrow")
        XCTAssertFalse(app.buttons["day-after"].isEnabled, "further than the calendar")
    }
    private static func says(_ word: String) -> NSPredicate { NSPredicate(format: "label CONTAINS[c] %@", word) }

    /// - Parameter settling: seconds until the sheets and the numbers of the day have stopped moving.
    @MainActor private func shootAll(_ screens: [String], _ language: String = "ru", locale: String = "ru_RU", look: String? = nil, _ arguments: [String] = [],
                                     settling: TimeInterval = 1) {
        for screen in screens {
            let name = [screen, language, look].compactMap { $0 }.joined(separator: "-")
            let app = open(screen, arguments, language: language, locale: locale)
            // The page of the widgets has nothing to press. With large text the buttons of the consent are below the edge, and a form makes only what is seen.
            let first = screen == "widgets" ? app.descendants(matching: .any).matching(NSPredicate(format: "label != ''")).firstMatch
                : screen == "consent" ? app.switches.firstMatch : app.buttons.firstMatch
            // Waiting takes a second even for what is there already.
            XCTAssertTrue(first.exists || first.waitForExistence(timeout: 15), "\(name): nothing on the screen")
            // A part of the screen may come later than the rest; one that never comes is a mistake.
            let spinner = app.activityIndicators.firstMatch
            XCTAssertTrue(!spinner.exists || spinner.waitForNonExistence(timeout: 20), "\(name): still loading")
            Thread.sleep(forTimeInterval: settling)
            shoot(app, name)
            XCTAssertEqual(app.state, .runningForeground, name)
        }
    }

    @MainActor private func open(_ screen: String, _ arguments: [String] = [], language: String = "en", locale: String = "en_GB") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestDemo", "-UITestScreen", screen, "-AppleLanguages", "(\(language))", "-AppleLocale", locale] + arguments
        app.launch()
        return app
    }
    @MainActor private func press(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 15), "not on the screen: \(element)")
        element.tap()
    }
    /// The card with the dial takes half of the screen, and a list makes only the rows that are seen: what is further down has to be scrolled to.
    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        if element.waitForExistence(timeout: 10) { return true }
        for _ in 0..<4 {
            app.swipeUp()
            if element.waitForExistence(timeout: 1) { return true }
        }
        return false
    }
    /// A tap in the middle of a SwiftUI toggle lands on its text and changes nothing: the switch itself is a child.
    @MainActor private func turnOn(_ toggle: XCUIElement) {
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "not on the screen: \(toggle)")
        let inner = toggle.switches.firstMatch
        if inner.exists { inner.tap() } else { toggle.tap() }
        XCTAssertEqual(toggle.value as? String, "1")
    }
    @MainActor private func shoot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
