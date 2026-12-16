import NutriKit
import XCTest
@testable import Nutri

/// The frame of the app with the server of the demo: the same `NutriSession` and `DiaryStore` as on a phone, only the network is a stand-in.
/// Runs in Xcode and, without a Mac, by scripts/typecheck/check.sh --test.
@MainActor
final class AppModelTests: XCTestCase {
    private func open(_ state: DemoState = .usual, _ screen: DemoScreen = .diary) async -> Demo {
        let demo = Demo(state)
        await demo.start(screen)
        return demo
    }
    /// Waits for what the app does by itself after a call has returned.
    private func wait(for what: String, _ isDone: () -> Bool) async {
        for _ in 0..<200 where !isDone() { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(isDone(), what)
    }

    func testOpensTheDay() async {
        let app = await open().app
        XCTAssertEqual(app.phase, .ready)
        XCTAssertEqual(app.today, DiaryDate("2026-12-10"))
        XCTAssertEqual(app.date, app.today)
        XCTAssertEqual(app.currentMeal, .dinner)
        XCTAssertEqual(app.day?.day.entries.count, 8)
        XCTAssertEqual(app.day?.day.goals?.kcal, 2300)
        XCTAssertNil(app.dayFailure)
        XCTAssertFalse(app.isWaitingForNetwork)
    }
    func testOtherPhases() async {
        var app = await open(.signedOut).app
        XCTAssertEqual(app.phase, .signedOut)
        XCTAssertNil(app.store)
        app = await open(.consent).app
        guard case .consent = app.phase else { return XCTFail("\(app.phase)") }
        app = await open(.oldVersion).app
        await wait(for: "the version is refused") { app.phase == .updateRequired }
    }
    func testConsentOpensTheDiary() async throws {
        let app = await open(.consent).app
        app.go(.recipe(id: "r"))
        try await app.giveConsent(ConsentMarks(adult: true, terms: true, health: true))
        XCTAssertEqual(app.phase, .ready)
        XCTAssertEqual(app.router.tab, .recipes, "the link has waited for the diary")
        XCTAssertEqual(app.router.recipes.count, 1)
    }

    func testAPlanBecomesTheTargets() async throws {
        let app = await open(.noMacros).app
        XCTAssertEqual(app.day?.day.goals?.lacksMacros, true)
        await app.take(.protein)
        let goals = try XCTUnwrap(app.day?.day.goals)
        XCTAssertEqual([goals.kcal, goals.protein, goals.fat, goals.carbs, goals.fiber], [2300, 173, 77, 230, 30], "fibre stays as it was")
        XCTAssertEqual(app.feedback?.haptic, .saved)
        XCTAssertNotNil(app.notice)
    }

    /// A new account gets to a number on the dial without the profile: five fields, "Calculate", "Set as target", then the plans.
    func testTheFirstTargetWithoutTheProfile() async throws {
        let app = await open(.newAccount).app
        let empty = try XCTUnwrap(app.day)
        XCTAssertNil(empty.day.goals?.kcal)
        XCTAssertTrue(app.offersBegin)
        XCTAssertFalse(DayNote.all(empty, failure: nil, offersBegin: true).contains(.noTarget), "the card asks instead")

        var draft = BeginDraft(app.me?.user, weight: nil)
        let nothing = try await app.calculateTarget(draft)
        XCTAssertNil(nothing, "nothing is asked while fields are empty")
        draft.person.sex = .female
        draft.person.birthYear = "1990"
        draft.person.height = "170"
        draft.weight = "65"
        let answer = try await app.calculateTarget(draft)
        let suggestion = try XCTUnwrap(answer)
        let kcal = try XCTUnwrap(suggestion.goals.kcal)
        XCTAssertFalse(suggestion.isRaisedToTheFloor)

        // The data are in the profile now, and the profile would ask for the same number.
        await wait(for: "the profile has the data") { app.me?.user.heightCm == 170 }
        let profile = try XCTUnwrap(PersonDraft(app.me?.user).calculation(weight: 65, pace: .keep))
        XCTAssertEqual(profile, draft.calculation(thisYear: app.today.year))
        let again = try await app.session.api.calculateGoals(profile)
        XCTAssertEqual(again.goals.kcal, kcal)
        // The weight is logged for today, as on the site.
        await wait(for: "the weight is sent") { app.pendingCount == 0 }
        let report = try await XCTUnwrap(app.store).refreshProgress()
        XCTAssertEqual(report.weight.latest?.kg, 65)
        XCTAssertEqual(report.weight.latest?.date, app.today)

        try await app.takeTarget(kcal: kcal)
        XCTAssertEqual(app.day?.day.goals?.kcal, kcal, "the number is on the dial")
        XCTAssertEqual(app.day?.day.goals?.lacksMacros, true, "the plans come next")
        XCTAssertFalse(app.offersBegin)
        await app.take(.balanced)
        XCTAssertNotNil(app.day?.day.goals?.protein)
    }
    func testTheFirstTargetIsRaisedTo1200() async throws {
        let app = await open(.newAccount).app
        var draft = BeginDraft(app.me?.user, weight: nil)
        draft.person.sex = .female
        draft.person.birthYear = "1940"
        draft.person.height = "150"
        draft.weight = "40"
        let answer = try await app.calculateTarget(draft)
        XCTAssertEqual(answer?.goals.kcal, 1200)
        XCTAssertEqual(answer?.isRaisedToTheFloor, true)
    }
    /// Without a network nothing is saved: the calculation goes first.
    func testTheFirstTargetWithoutANetwork() async throws {
        let demo = await open(.newAccount), app = demo.app
        var draft = BeginDraft(app.me?.user, weight: nil)
        draft.person.sex = .male
        draft.person.birthYear = "1985"
        draft.person.height = "180"
        draft.weight = "82"
        await demo.server.setOffline(true)
        do {
            _ = try await app.calculateTarget(draft)
            XCTFail("calculated without a network")
        } catch {
            XCTAssertEqual(ErrorText.optional(error), String(localized: "No connection"))
        }
        XCTAssertNil(app.me?.user.heightCm)
        XCTAssertEqual(app.pendingCount, 0, "no weight waits")
        XCTAssertTrue(app.offersBegin)
    }
    /// Closed, the card stays closed; "Set a target" stays under the dial. A sign-out forgets it.
    func testTheClosedCardDoesNotComeBack() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "begin-" + UUID().uuidString))
        let demo = Demo(.newAccount, settings: AppSettings(defaults))
        await demo.start(.diary)
        let app = demo.app
        XCTAssertTrue(app.offersBegin)
        app.closeBegin()
        XCTAssertFalse(app.offersBegin)
        XCTAssertTrue(DayNote.all(try XCTUnwrap(app.day), failure: nil, offersBegin: app.offersBegin).contains(.noTarget))
        await app.refresh()
        XCTAssertFalse(app.offersBegin)
        XCTAssertTrue(AppSettings(defaults).isBeginClosed, "kept on the phone")
        app.settings.reset()
        XCTAssertFalse(AppSettings(defaults).isBeginClosed)
    }

    /// What "≥" and "≈" mean is said once on a phone: all of the first day a sign is on the page, until it is closed. A sign-out does not bring it
    /// back, and a day without signs does not use it up.
    func testTheLineAboutTheSignsComesOnce() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "signs-" + UUID().uuidString))
        let empty = Demo(.emptyDay, settings: AppSettings(defaults))
        await empty.start(.diarySigns)
        XCTAssertEqual(empty.app.day?.day.entries.count, 0)
        XCTAssertFalse(empty.app.offersMarksHint, "no sign, no line")

        let demo = Demo(settings: AppSettings(defaults))
        await demo.start(.diarySigns)
        let app = demo.app
        XCTAssertTrue(try XCTUnwrap(app.day).counted.showsSigns)
        XCTAssertTrue(app.offersMarksHint)
        app.sawMarksHint()
        XCTAssertEqual(app.settings.marksHintDay, app.today)
        XCTAssertTrue(app.offersMarksHint, "all of the first day")
        app.settings.marksHintDay = app.today.adding(days: -1)
        XCTAssertFalse(app.offersMarksHint, "not on another day")

        app.settings.marksHintDay = app.today
        app.closeMarksHint()
        XCTAssertFalse(app.offersMarksHint)
        app.settings.reset()
        XCTAssertTrue(AppSettings(defaults).isMarksHintClosed, "it is about the phone, not about the account")
        XCTAssertNotNil(Mark.atLeast.explanation)
        XCTAssertNil(Mark.unknown.explanation, "the dash says itself")
    }

    /// The norms of vitamins come with the day and follow the sex and the age.
    func testTheDayIsAskedAgainAfterTheYearOfBirth() async throws {
        let demo = Demo(clock: { Date() })
        await demo.start(.diary)
        let app = demo.app
        try await Task.sleep(for: .milliseconds(200))
        let before = try XCTUnwrap(app.day?.loadedAt)
        _ = try await app.session.updateProfile(ProfileChange(birthYear: .set(1960)))
        await wait(for: "a fresh day") { app.day?.loadedAt.map { $0 > before } ?? false }
    }

    /// The account speaks the language of the app. Without a network nothing breaks and the change waits; then the day and the recent foods are
    /// read again, with the names of the new language.
    func testTheAccountFollowsTheLanguageOfTheApp() async throws {
        let demo = Demo(clock: { Date() })
        await demo.start(.diary)
        let app = demo.app
        let before = try XCTUnwrap(app.me?.user.language)
        XCTAssertEqual(before, app.language, "the demo account speaks the language of the app")
        // Another language in Settings > Apps > nutri.
        let other: AppLanguage = before == .lt ? .ru : .lt
        app.language = other

        await demo.server.setOffline(true)
        await app.followLanguage()
        XCTAssertEqual(app.me?.user.language, before, "nothing without a network")
        XCTAssertEqual(app.phase, .ready)
        XCTAssertNotNil(app.day, "the day stays on the screen")

        await demo.server.setOffline(false)
        let recent = app.versions.recentFoods
        let loaded = try XCTUnwrap(app.day?.loadedAt)
        try await Task.sleep(for: .milliseconds(20))
        await app.becameActive()
        await wait(for: "the account speaks the language of the app") { app.me?.user.language == other }
        let account = try await app.session.api.me()
        XCTAssertEqual(account.user.language, other, "the server has it")
        await wait(for: "the recent foods are read again") { app.versions.recentFoods > recent }
        await wait(for: "the day is read again") { app.day?.loadedAt.map { $0 > loaded } ?? false }

        // Changed on another device: the app puts it back as soon as it hears of it.
        _ = try await app.session.api.updateProfile(ProfileChange(language: before))
        await app.refreshAccount()
        var said = before
        for _ in 0..<200 where said != other {
            try await Task.sleep(for: .milliseconds(10))
            said = try await app.session.api.me().user.language
        }
        XCTAssertEqual(said, other, "put back on the server")
    }

    func testLogAndUndo() async throws {
        let app = await open().app
        let foods = await app.store?.recentFoods()?.value ?? []
        let store = try XCTUnwrap(app.store)
        let food: Food
        if let first = foods.first { food = first } else { food = try await store.refreshRecentFoods()[0] }
        let done = await app.log([.food(food, grams: 180, date: app.date, meal: .dinner)])
        XCTAssertTrue(done)
        XCTAssertEqual(app.day?.day.entries.count, 9, "on the screen at once")
        XCTAssertEqual(app.feedback?.haptic, .saved)
        let notice = try XCTUnwrap(app.notice)
        await wait(for: "the queue is sent") { app.pendingCount == 0 }
        notice.undo?()
        await wait(for: "taken back") { app.day?.day.entries.count == 8 }
        await wait(for: "the queue is sent") { app.pendingCount == 0 }
        await app.refresh()
        XCTAssertEqual(app.day?.day.entries.count, 8, "the server agrees")
    }
    func testDeleteAndUndo() async throws {
        let app = await open().app
        let entry = try XCTUnwrap(app.day?.day.entries.first)
        await app.delete(entry)
        XCTAssertEqual(app.day?.day.entries.count, 7)
        XCTAssertEqual(app.feedback?.haptic, .deleted)
        await wait(for: "the queue is sent") { app.pendingCount == 0 }
        app.notice?.undo?()
        await wait(for: "it is back") { app.day?.day.entries.contains { $0.id == entry.id } == true }
        await wait(for: "the queue is sent") { app.pendingCount == 0 }
        await app.refresh()
        XCTAssertEqual(app.day?.day.entries.count, 8, "the server agrees")
    }
    func testUpdateAndMove() async throws {
        let app = await open().app
        let entry = try XCTUnwrap(app.day?.day.entries.first { $0.id == "t2" })
        await app.update(entry, EntryChange(grams: 55, meal: .dinner))
        await wait(for: "the queue is sent") { app.pendingCount == 0 }
        await app.refresh()
        let changed = try XCTUnwrap(app.day?.day.entries.first { $0.id == "t2" })
        XCTAssertEqual(changed.meal, .dinner)
        XCTAssertEqual(try XCTUnwrap(changed.nutrients.kcal), 85, accuracy: 1)
    }

    func testOffline() async {
        let app = await open(.offline).app
        XCTAssertEqual(app.phase, .ready)
        XCTAssertEqual(app.day?.day.entries.count, 9)
        XCTAssertEqual(app.pendingCount, 1)
        XCTAssertNotNil(app.dayFailure)
        await wait(for: "it says that the entry waits") { app.isWaitingForNetwork }
        let saved = await app.store?.recipes()?.value.count
        XCTAssertEqual(saved, 2)
        let done = await app.attempt { _ = try await app.session.api.progress() }
        XCTAssertFalse(done)
        XCTAssertNotNil(app.notice)
        XCTAssertEqual(app.feedback?.haptic, .failed)
    }
    func testOtherDay() async throws {
        let app = await open().app
        await app.show(app.today.adding(days: -1))
        XCTAssertEqual(app.day?.day.date, DiaryDate("2026-12-09"))
        XCTAssertEqual(app.day?.day.isIncomplete(.kcal), true, "the jam")
        XCTAssertFalse(app.isToday)
        app.openAdd(meal: .lunch)
        XCTAssertEqual(app.addTarget, AddTarget(date: app.date, meal: .lunch), "the day on the screen")
        XCTAssertEqual(app.router.tab, .add)
        app.go(.add(meal: nil))
        XCTAssertEqual(app.addTarget, AddTarget(date: app.today, meal: .dinner), "a link means today")
    }
    /// The arrows: from today to yesterday and back in one tap each; forward no further than tomorrow, as the calendar; "Today" from anywhere.
    func testTurnsTheDays() async throws {
        let app = await open().app
        let today = try XCTUnwrap(DiaryDate("2026-12-10")), tomorrow = try XCTUnwrap(DiaryDate("2026-12-11"))
        XCTAssertEqual(app.latestDate, tomorrow)
        await app.turnDay(by: -1)
        XCTAssertEqual(app.date, today.adding(days: -1))
        XCTAssertEqual(app.day?.day.date, app.date, "the title and the list change together")
        XCTAssertEqual(app.day?.day.isIncomplete(.kcal), true, "the jam of yesterday")
        XCTAssertEqual(app.nextDate, today)
        await app.turnDay(by: 1)
        XCTAssertTrue(app.isToday)
        XCTAssertEqual(app.day?.day.entries.count, 8)

        await app.turnDay(by: 1)
        XCTAssertEqual(app.date, tomorrow)
        XCTAssertNil(app.nextDate, "the arrow is off")
        await app.turnDay(by: 1)
        XCTAssertEqual(app.date, tomorrow, "no further than the calendar")
        XCTAssertEqual(DayPicker.latest(app), tomorrow.moment(hour: 23, in: app.clock.timeZone), "the calendar has the same edge")

        for _ in 0..<5 { await app.turnDay(by: -1) }
        XCTAssertEqual(app.date, today.adding(days: -4))
        await app.showToday()
        XCTAssertTrue(app.isToday)
        XCTAssertEqual(app.day?.day.date, today)
    }
    /// Two quick taps are two days, though the first day is still being read when the second tap comes.
    func testQuickTapsAreNotLost() async {
        let app = await open().app
        async let first: Void = app.turnDay(by: -1)
        async let second: Void = app.turnDay(by: -1)
        _ = await (first, second)
        XCTAssertEqual(app.date, app.today.adding(days: -2))
        XCTAssertEqual(app.day?.day.date, app.date)
    }
    /// Without a network the days the phone has seen are there as before, and so is the saved copy of today.
    func testTurnsTheDaysOffline() async {
        let app = await open(.offline).app
        await app.turnDay(by: -1)
        XCTAssertEqual(app.day?.day.date, app.today.adding(days: -1))
        await app.turnDay(by: 1)
        XCTAssertTrue(app.isToday)
        XCTAssertEqual(app.day?.day.entries.count, 9, "the saved copy, with the entry that waits")
        XCTAssertNotNil(app.dayFailure)
    }
    func testPlaces() async throws {
        let app = await open().app
        app.open(try XCTUnwrap(URL(string: "nutri://scan?meal=lunch")))
        XCTAssertEqual(app.router.tab, .add)
        XCTAssertEqual(app.router.addAction, .scan)
        XCTAssertEqual(app.addTarget.meal, .lunch)
        app.go(.profile)
        XCTAssertEqual(app.router.sheet, .profile)
        app.go(.weigh)
        XCTAssertNil(app.router.sheet)
        XCTAssertEqual(app.router.tab, .progress)
        XCTAssertTrue(app.router.isWeighing)
        app.go(.welcome(token: "secret"))
        XCTAssertEqual(app.router.sheet, .setPassword(token: "secret"))
    }

    func testFoodGoesToHealthFromTheDayItWasSwitchedOn() async throws {
        let app = await open().app
        let health = try XCTUnwrap(app.platform.health as? HealthStandIn)
        await app.updateHealth()
        var written = await health.meals.count
        XCTAssertEqual(written, 0, "nothing without the switch")

        let access = try await app.writeFoodToHealth(true)
        XCTAssertEqual(access, .allowed)
        XCTAssertEqual(app.settings.health.foodSince, app.today)
        written = await health.meals.count
        let today = app.day?.day.entries ?? []
        XCTAssertEqual(written, today.filter { $0.nutrients.kcal != nil }.count, "today only")

        // Every change follows by itself.
        let entry = try XCTUnwrap(today.first)
        await app.delete(entry)
        var isThere = true
        for _ in 0..<200 where isThere {
            isThere = await health.meals[entry.id] != nil
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(isThere, "deleted in the diary, deleted in Health")

        try await app.writeWeightToHealth(true)
        await app.logWeight(64.4)
        try await app.removeFromHealth()
        written = await health.meals.count
        XCTAssertEqual(written, 0)
        written = await health.weighings.count
        XCTAssertEqual(written, 0, "weight too")
        XCTAssertFalse(app.settings.health.writesFood)
        XCTAssertFalse(app.settings.health.writesWeight)
    }
    func testWeightAndHealth() async throws {
        let app = await open().app
        let health = try XCTUnwrap(app.platform.health as? HealthStandIn)
        await app.logWeight(64.2)
        var written = await health.weighings.count
        XCTAssertEqual(written, 0)
        try await app.writeWeightToHealth(true)
        await app.logWeight(64.4)
        written = await health.weighings.count
        XCTAssertEqual(written, 1)
        await app.deleteWeight(on: app.today)
        written = await health.weighings.count
        XCTAssertEqual(written, 0)

        try await app.readFromHealth(.weight, true)
        XCTAssertFalse(app.settings.health.addsWeightToDiary, "reading alone sends nothing to the diary")
        app.addHealthWeightsToDiary(true)
        XCTAssertEqual(app.settings.health.weightSince, app.today)
        try await app.readFromHealth(.weight, false)
        XCTAssertFalse(app.settings.health.addsWeightToDiary)
    }

    func testSignOutLeavesNothing() async {
        let app = await open().app
        app.settings.health.foodSince = app.today
        app.openAdd()
        await app.signOut()
        XCTAssertEqual(app.phase, .signedOut)
        XCTAssertNil(app.store)
        XCTAssertNil(app.day)
        XCTAssertNil(app.me)
        XCTAssertFalse(app.settings.health.writesFood)
        XCTAssertEqual(app.router.tab, .diary)
    }
    func testSignInAgain() async throws {
        let app = await open(.signedOut).app
        try await app.signIn(email: "anna@example.com", password: "0123456789")
        XCTAssertEqual(app.phase, .ready)
        await wait(for: "the day has come") { app.day?.day.entries.count == 8 }
    }

    /// Every screen a script can ask for opens something.
    func testScreensForScreenshots() async {
        for screen in DemoScreen.allCases {
            let app = await open(screen.state, screen).app
            switch screen {
            case .dayDetails: XCTAssertEqual(app.router.sheet, .dayDetails)
            case .nutrients: XCTAssertEqual(app.router.sheet, .nutrients(.day))
            case .entry: XCTAssertNotNil(app.router.sheet)
            case .calendar: XCTAssertEqual(app.router.sheet, .calendar)
            case .gaps: XCTAssertEqual(app.router.sheet, .gaps)
            case .profile: XCTAssertEqual(app.router.sheet, .profile)
            case .profileTargets, .profileHealth, .profileConnections, .profileSignIn, .profileDeletion:
                XCTAssertEqual(app.router.sheet, .profile)
                XCTAssertNotNil(app.router.profilePage)
            case .add: XCTAssertEqual(app.router.tab, .add)
            case .scan, .scanProduct, .addSearch, .addPhrase, .addLabel, .addQuick, .addFood, .foodCard:
                XCTAssertEqual(app.router.tab, .add)
                XCTAssertNotNil(app.router.addAction)
            case .recipes: XCTAssertEqual(app.router.tab, .recipes)
            case .recipe, .recipeEditor, .recipeFacts:
                XCTAssertEqual(app.router.tab, .recipes)
                XCTAssertEqual(app.router.recipes.count, 1)
            case .progress, .progressBody: XCTAssertEqual(app.router.tab, .progress)
            case .diaryLunch, .diaryDish: XCTAssertEqual(app.router.mealToShow, .lunch)
            case .entryDish:
                if case .entry(let entry)? = app.router.sheet { XCTAssertTrue(entry.isDish) } else { XCTFail("no sheet of the dish") }
            case .diaryRefused:
                XCTAssertEqual(app.router.mealToShow, .dinner)
                XCTAssertEqual(app.rejected.count, 1)
            case .rejected: XCTAssertEqual(app.router.sheet, .rejected)
            case .diaryEmpty:
                XCTAssertEqual(app.day?.day.entries.count, 0)
                XCTAssertEqual(app.currentMeal, .breakfast)
            case .diaryPlans: XCTAssertEqual(app.day?.day.goals?.lacksMacros, true)
            case .diaryBegin: XCTAssertTrue(app.offersBegin)
            case .diarySigns: XCTAssertTrue(app.offersMarksHint)
            case .diaryYesterday: XCTAssertEqual(app.day?.day.date, app.today.adding(days: -1))
            case .diary, .diaryOffline, .signIn, .consent, .update, .widgets: XCTAssertNil(app.router.sheet)
            }
        }
    }

    /// The answers of the demo are read by the code that reads the real server.
    func testDemoServerSpeaksAsTheRealOne() async throws {
        let app = await open().app, api = app.session.api, store = try XCTUnwrap(app.store)
        let report = try await store.refreshProgress()
        XCTAssertEqual(report.weight.latest?.date, app.today)
        let recipes = try await store.refreshRecipes()
        XCTAssertEqual(recipes.count, 2)
        let recipe = try await store.refreshRecipe(id: recipes[0].id)
        XCTAssertEqual(recipe.items?.count, 3)
        let weights = try await api.series(.weight, .days(90))
        XCTAssertGreaterThan(weights.points.count, 25)
        let kcal = try await api.series(.kcal, .days(30))
        XCTAssertTrue(kcal.points.contains { $0.isIncomplete })
        let stats = try await api.stats(days: 7)
        XCTAssertEqual(stats.loggedDays, 6)
        let found = try await store.food(barcode: "4770000000013")
        XCTAssertNotNil(found)
        let connections = try await api.connections()
        XCTAssertEqual(connections.first?.name, "Claude")
        let actions = try await api.auditLog()
        XCTAssertFalse(actions.isEmpty)
        try await api.revokeConnection(id: try XCTUnwrap(connections.first).id)
        let left = try await api.connections()
        XCTAssertTrue(left.isEmpty)
        let suggested = try await api.calculateGoals(GoalCalculation(sex: .female, birthYear: 1990, heightCm: 170, weightKg: 65, activity: 1.4))
        XCTAssertGreaterThan(try XCTUnwrap(suggested.goals.kcal), 1200)
        _ = try await app.session.updateProfile(ProfileChange(heightCm: .set(171), goalWeightKg: .clear))
        let me = await app.session.state.me
        XCTAssertEqual(me?.user.heightCm, 171)
        XCTAssertNil(me?.user.goalWeightKg)
        await app.logWeight(65.8)
        await wait(for: "the weight is sent") { app.pendingCount == 0 }
        let later = try await store.refreshProgress()
        XCTAssertEqual(later.weight.latest?.kg, 65.8)
    }
    func testDemoServerKeepsARecipe() async throws {
        let app = await open().app, store = try XCTUnwrap(app.store), id = LocalID.make()
        let draft = RecipeDraft(name: "Soup", servings: 2, items: [RecipeDraft.Item(name: "Rice", grams: 200, per100: Nutrients(kcal: 130))])
        let saved = try await store.createRecipe(draft, id: id)
        XCTAssertEqual(saved.id, id)
        XCTAssertEqual(try XCTUnwrap(saved.perServing.kcal), 130, accuracy: 1)
        _ = try await app.session.api.createRecipe(draft, id: id)
        var all = try await store.refreshRecipes()
        XCTAssertEqual(all.count, 3, "the same id is the same recipe")
        try await store.deleteRecipe(id: id)
        all = try await store.refreshRecipes()
        XCTAssertEqual(all.count, 2)
    }
}
