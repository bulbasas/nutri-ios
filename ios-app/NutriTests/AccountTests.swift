import NutriKit
import XCTest
@testable import Nutri

/// Who is signed in, whose settings these are, what day it is: what must not go wrong between two people, two days and two time zones.
@MainActor
final class AccountTests: XCTestCase {
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!
    private let marks = ConsentMarks(adult: true, terms: true, health: true)

    private func wait(for what: String, _ isDone: () async -> Bool) async {
        for _ in 0..<200 {
            if await isDone() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTFail(what)
    }

    // MARK: The time zone

    func testAnotherTimeZoneIsOffered() async {
        let zone = tokyo
        let app = await started(Demo(phoneZone: { zone })).app
        XCTAssertEqual(app.offeredTimeZone, tokyo)
        app.settings.hiddenTimeZone = tokyo.identifier
        XCTAssertNil(app.offeredTimeZone)
        app.settings.hiddenTimeZone = "America/Lima"
        XCTAssertNotNil(app.offeredTimeZone, "hidden for that zone only")
        app.openAdd(meal: .lunch)
        await app.useTimeZoneOfPhone()
        // 19:04 in Vilnius is 2:04 of the next day in Tokyo.
        await wait(for: "the diary has moved") { app.today == DiaryDate("2026-12-11") }
        XCTAssertEqual(app.me?.user.timeZoneID, "Asia/Tokyo")
        XCTAssertNil(app.offeredTimeZone)
        XCTAssertEqual(app.date, app.today)
        XCTAssertEqual(app.addTarget.date, app.today)
    }
    func testTheSameClockIsNotAnotherTime() async {
        let app = await started(Demo(phoneZone: { TimeZone(identifier: "Europe/Riga")! })).app
        XCTAssertNil(app.offeredTimeZone)
        XCTAssertEqual(TimeZoneText.city(tokyo, language: .en), "Tokyo")
        XCTAssertEqual(TimeZoneText.city(TimeZone(identifier: "Europe/Vilnius")!, language: .ru), "Вильнюс")
    }
    func testFirstConsentTakesTheZoneOfThePhone() async throws {
        let zone = tokyo
        let app = await started(Demo(.consent, phoneZone: { zone })).app
        try await app.giveConsent(marks)
        XCTAssertEqual(app.me?.user.timeZoneID, "Asia/Tokyo")
        XCTAssertNil(app.offeredTimeZone)
    }

    // MARK: Midnight

    private func lateEvening() async -> (AppModel, MovingClock) {
        let clock = MovingClock(Demo.evening.addingTimeInterval(4.8 * 3600))
        return (await started(Demo(clock: { clock.now })).app, clock)
    }
    func testAddGoesToTheNewDay() async {
        let (app, clock) = await lateEvening()
        app.openAdd(meal: .dinner)
        XCTAssertEqual(app.addTarget.date, DiaryDate("2026-12-10"))
        clock.advance(3600)
        await app.becameActive()
        XCTAssertEqual(app.date, DiaryDate("2026-12-11"))
        XCTAssertEqual(app.addTarget, AddTarget(date: app.today, meal: app.currentMeal))
    }
    /// From a notification or Siri: the app has not heard of the new day yet.
    func testLinksBeginWithTheNewDay() async {
        let (app, clock) = await lateEvening()
        clock.advance(3600)
        app.go(.add(meal: .breakfast))
        XCTAssertEqual(app.addTarget, AddTarget(date: DiaryDate("2026-12-11")!, meal: .breakfast))
        clock.advance(24 * 3600)
        app.openAdd()
        XCTAssertEqual(app.addTarget.date, DiaryDate("2026-12-12"))
        clock.advance(24 * 3600)
        app.go(.diary(nil))
        XCTAssertEqual(app.date, DiaryDate("2026-12-13"))
        await wait(for: "the new day is read") { app.day?.day.date == app.date }
    }
    func testAChosenDayStays() async {
        let (app, clock) = await lateEvening(), chosen = DiaryDate("2026-12-08")!
        await app.show(chosen)
        app.openAdd(meal: .lunch)
        clock.advance(3600)
        await app.becameActive()
        XCTAssertEqual(app.date, chosen)
        XCTAssertEqual(app.addTarget, AddTarget(date: chosen, meal: .lunch))
        app.openAdd()
        XCTAssertEqual(app.addTarget.date, chosen)
    }

    // MARK: Leaving

    func testWithoutTheConsentNothingShowsTheDiary() async throws {
        let widgets = CountingWidgets()
        let app = await started(Demo { $0.widgets = widgets }).app
        let reminders = try XCTUnwrap(app.platform.reminders as? RemindersStandIn)
        app.settings.reminders.breakfast.isOn = true
        await app.planReminders()
        var planned = await reminders.planned.count
        XCTAssertGreaterThan(planned, 0)

        let before = widgets.reloads
        try await app.session.revokeHealthConsent()
        await wait(for: "the consent is asked for") { if case .consent = app.phase { true } else { false } }
        await wait(for: "the widgets are read again") { widgets.reloads > before }
        await wait(for: "no reminders") { await reminders.planned.isEmpty }
        XCTAssertTrue(app.settings.reminders.breakfast.isOn, "the settings wait")

        try await app.giveConsent(marks)
        XCTAssertEqual(app.phase, .ready)
        await wait(for: "the reminders are back") { await !reminders.planned.isEmpty }
        planned = await reminders.planned.count
        XCTAssertGreaterThan(planned, 0)
    }

    func testAnotherPersonGetsNoSwitches() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "account-" + UUID().uuidString))
        var settings = AppSettings(defaults)
        settings.personID = "somebody"
        settings.health.writesWeight = true
        settings.reminders.lunch.isOn = true
        settings.appearance = .dark
        // The session of somebody has expired, the app was started again.
        settings = AppSettings(defaults)
        XCTAssertEqual(settings.personID, "somebody")
        let app = await started(Demo(.signedOut, settings: settings)).app
        try await app.signIn(email: "anna@example.com", password: "0123456789")
        XCTAssertFalse(app.settings.health.writesWeight)
        XCTAssertFalse(app.settings.reminders.lunch.isOn)
        XCTAssertEqual(app.settings.appearance, .dark, "this one is about the phone")
        XCTAssertEqual(app.settings.personID, "demo")
    }
    func testTheSamePersonKeepsTheSwitches() async throws {
        let settings = AppSettings(try XCTUnwrap(UserDefaults(suiteName: "account-" + UUID().uuidString)))
        settings.personID = "demo"
        settings.reminders.lunch.isOn = true
        let app = await started(Demo(.signedOut, settings: settings)).app
        try await app.signIn(email: "anna@example.com", password: "0123456789")
        XCTAssertTrue(app.settings.reminders.lunch.isOn)
    }

    func testRevokedAppleIDDoesNotTakeUnsentChanges() async throws {
        let demo = await started(Demo(.offline)), app = demo.app
        XCTAssertEqual(app.pendingCount, 1)
        app.settings.reminders.lunch.isOn = true
        await app.appleIDWasRevoked()
        XCTAssertEqual(app.phase, .expired)
        XCTAssertTrue(app.settings.reminders.lunch.isOn)
        await demo.server.setOffline(false)
        try await app.signIn(email: "anna@example.com", password: "0123456789")
        XCTAssertEqual(app.phase, .ready)
        await wait(for: "the change is sent") { app.pendingCount == 0 && app.day?.day.entries.count == 9 }
        // Everything is on the server: now it is a sign-out.
        await app.appleIDWasRevoked()
        XCTAssertEqual(app.phase, .signedOut)
        XCTAssertFalse(app.settings.reminders.lunch.isOn)
    }

    func testRemovalFromHealthIsHonest() async throws {
        let closed = await started(Demo { $0.health = HealthStandIn(access: .denied) }).app
        XCTAssertFalse(closed.mayRemoveFromHealth)
        do {
            try await closed.removeFromHealth()
            XCTFail("nothing was removed")
        } catch { XCTAssertEqual(error as? HealthFailure, .notAllowed) }

        // Also before the diary is open.
        let app = await started(Demo(.consent)).app, health = try XCTUnwrap(app.platform.health as? HealthStandIn)
        await health.save(HealthWeightSample(id: "2026-12-01", version: 1, moment: Demo.evening, kg: 65))
        XCTAssertTrue(app.mayRemoveFromHealth)
        try await app.removeFromHealth()
        let left = await health.weighings.count
        XCTAssertEqual(left, 0)
    }

    func testExportedFileDoesNotStay() async throws {
        let app = await started(Demo()).app
        let file = try ExportFile(Data("{}".utf8), date: app.today)
        XCTAssertEqual(file.url.lastPathComponent, "nutri-2026-12-10.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.url.path))
        await app.signOut()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))
        // The app was closed with the share sheet open.
        let left = try ExportFile(Data("{}".utf8), date: app.today)
        _ = await started(Demo())
        XCTAssertFalse(FileManager.default.fileExists(atPath: left.url.path))
    }

    /// App Store 4.8.
    func testGoogleNeedsAppleBesideIt() async {
        func config(google: Bool, apple: Bool) -> ServerConfig { ServerConfig(version: "1", mcpURL: "", google: google, apple: apple) }
        XCTAssertFalse(GoogleOffer.isShown(config(google: true, apple: false), isRelease: true, isTestBuild: false))
        XCTAssertTrue(GoogleOffer.isShown(config(google: true, apple: false), isRelease: false, isTestBuild: false))
        XCTAssertTrue(GoogleOffer.isShown(config(google: true, apple: true), isRelease: true, isTestBuild: false))
        XCTAssertFalse(GoogleOffer.isShown(config(google: false, apple: true), isRelease: true, isTestBuild: false))
        // A build for TestFlight testers: Google even without Apple, but not when the server has no Google.
        XCTAssertTrue(GoogleOffer.isShown(config(google: true, apple: false), isRelease: true, isTestBuild: true))
        XCTAssertFalse(GoogleOffer.isShown(config(google: false, apple: false), isRelease: true, isTestBuild: true))
        // This test runs in a build that is not for testers.
        XCTAssertFalse(GoogleOffer.isTestBuild)
    }

    func testGoogleIsLinkedAndUnlinked() async throws {
        let app = await started(Demo()).app
        XCTAssertEqual(app.config?.linksGoogle, true)
        XCTAssertEqual(app.me?.user.googleLinked, false)
        try await app.linkGoogle()
        _ = try await app.session.refreshProfile()
        await wait(for: "Google is linked") { app.me?.user.googleLinked == true }
        try await app.session.api.unlinkGoogle()
        _ = try await app.session.refreshProfile()
        await wait(for: "Google is unlinked") { app.me?.user.googleLinked == false }
    }
    /// The sheet was closed, or it brought what belongs to a sign-in.
    func testNothingIsLinkedWithoutAnAnswer() async throws {
        for answer in [nil, "nutri://auth", "nutri://auth?login=demo"] {
            let app = await started(Demo(configure: { $0.google = GoogleSignInStandIn(answer: answer.flatMap { URL(string: $0) }) })).app
            try await app.linkGoogle()
            let me = try await app.session.refreshProfile().me
            XCTAssertEqual(me?.user.googleLinked, false, answer ?? "closed")
        }
    }

    // MARK: Two taps

    func testPressedTwiceIsLoggedOnce() async throws {
        let app = await started(Demo()).app
        let entry = NewEntry.quick(name: "Coffee", kcal: 40, date: app.date, meal: .dinner)
        async let one = app.log([entry])
        async let two = app.log([entry])
        _ = await (one, two)
        await wait(for: "sent") { app.pendingCount == 0 }
        await app.log([entry])
        await wait(for: "sent") { app.pendingCount == 0 }
        await app.refresh()
        XCTAssertEqual(app.day?.day.entries.count, 9)
    }
    func testMealIsCopiedOnce() async {
        let app = await started(Demo(.emptyDay)).app, yesterday = app.today.adding(days: -1)
        async let one = app.repeatMeal(.breakfast, from: yesterday)
        async let two = app.repeatMeal(.breakfast, from: yesterday)
        let done = await [one, two]
        XCTAssertEqual(done.filter { $0 }.count, 1)
        let names = app.day?.day.entries.map(\.name) ?? []
        XCTAssertFalse(names.isEmpty)
        XCTAssertEqual(Set(names).count, names.count)
    }

    private func started(_ demo: Demo) async -> Demo {
        await demo.start()
        return demo
    }
}

final class MovingClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(_ start: Date) { value = start }
    var now: Date { lock.withLock { value } }
    func advance(_ seconds: TimeInterval) { lock.withLock { value += seconds } }
}
private final class CountingWidgets: WidgetReloading, @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var reloads: Int { lock.withLock { count } }
    func reloadWidgets() { lock.withLock { count += 1 } }
}

/// The charts come from the phone first.
@MainActor
final class SavedChartsTests: XCTestCase {
    func testChartsOfThePhone() async throws {
        let demo = Demo()
        await demo.start()
        let first = ProgressModel()
        await first.readCharts(demo.app, .week, .quarter)
        XCTAssertTrue(first.stats.isEmpty, "nothing was loaded yet")
        await first.refresh(demo.app, .week, .quarter)
        XCTAssertNotNil(first.stats[.week])
        XCTAssertNil(first.statsSavedAt[.week], "fresh from the server")

        await demo.server.setOffline(true)
        let second = ProgressModel()
        await second.readCharts(demo.app, .week, .quarter)
        XCTAssertNotNil(second.stats[.week])
        XCTAssertEqual(second.statsSavedAt[.week], Demo.evening)
        XCTAssertEqual(second.weightsSavedAt[.quarter], Demo.evening)
        await second.refresh(demo.app, .week, .quarter)
        XCTAssertNotNil(second.statsFailure)
        XCTAssertNotNil(second.stats[.week], "what was saved stays on the screen")
        XCTAssertNotNil(second.statsSavedAt[.week])
        XCTAssertNil(second.stats[.month])
    }
}
