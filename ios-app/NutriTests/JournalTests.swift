import NutriKit
import XCTest
@testable import Nutri

/// What the diary and the sheet of an entry count, on the day of the demo.
@MainActor
final class JournalTests: XCTestCase {
    /// The large title has a single line: in a large text size about eleven letters fit.
    func testTheDateOfALargeTitleIsShort() async {
        let today = DiaryDate("2026-12-10")!, day = DiaryDate("2026-09-23")!
        let short = DayText.title(day, today: today, isShort: true)
        XCTAssertLessThan(short.count, 10, short)
        XCTAssertGreaterThan(DayText.title(day, today: today).count, short.count)
        XCTAssertEqual(DayText.title(today, today: today, isShort: true), DayText.title(today, today: today))
    }
    /// VoiceOver names the day that has opened: a near one by its word and its date, a farther one by the date.
    func testTheNewDayIsSpoken() async {
        let today = DiaryDate("2026-12-10")!
        let yesterday = DayText.spoken(today.adding(days: -1), today: today)
        XCTAssertTrue(yesterday.hasPrefix(DayText.title(today.adding(days: -1), today: today) + ", "), yesterday)
        XCTAssertTrue(yesterday.hasSuffix(DayText.long(today.adding(days: -1), today: today)), yesterday)
        XCTAssertEqual(DayText.spoken(today.adding(days: -3), today: today), DayText.long(today.adding(days: -3), today: today))
    }

    /// The card turns the day only for a finger that goes sideways far enough, or flicks; up and down is the list's.
    func testTheSideSwipe() async {
        XCTAssertEqual(DaySwipe.step(CGSize(width: 90, height: 10), predicted: CGSize(width: 120, height: 10)), -1, "to the right: the day before")
        XCTAssertEqual(DaySwipe.step(CGSize(width: -90, height: 10), predicted: CGSize(width: -120, height: 10)), 1, "to the left: the day after")
        XCTAssertEqual(DaySwipe.step(CGSize(width: -30, height: 0), predicted: CGSize(width: -200, height: 0)), 1, "a quick flick")
        XCTAssertNil(DaySwipe.step(CGSize(width: 30, height: 0), predicted: CGSize(width: 35, height: 0)), "too short")
        XCTAssertNil(DaySwipe.step(CGSize(width: 70, height: 0), predicted: CGSize(width: -40, height: 0)), "brought back")
        XCTAssertNil(DaySwipe.step(CGSize(width: 80, height: 120), predicted: CGSize(width: 100, height: 300)), "a scroll")

        XCTAssertEqual(DaySwipe.pull(CGSize(width: 10, height: 200), canGoForward: true), 0, "the card stays while the list scrolls")
        XCTAssertEqual(DaySwipe.pull(CGSize(width: 60, height: 0), canGoForward: true), 18, accuracy: 0.01)
        XCTAssertEqual(DaySwipe.pull(CGSize(width: 400, height: 0), canGoForward: true), Space.s8, "not far")
        XCTAssertLessThan(abs(DaySwipe.pull(CGSize(width: -100, height: 0), canGoForward: false)), abs(DaySwipe.pull(CGSize(width: -100, height: 0), canGoForward: true)),
                          "hardly towards a day the diary does not open")
    }

    private func open(_ state: DemoState = .usual) async -> AppModel {
        let demo = Demo(state)
        await demo.start(.diary)
        return demo.app
    }

    func testMealsAndSignatures() async throws {
        let app = await open()
        let state = try XCTUnwrap(app.day)
        let journal = Journal(state)
        XCTAssertEqual(journal.meals.map(\.meal), [.breakfast, .lunch, .dinner, .snack])
        XCTAssertEqual(journal.meals.flatMap(\.rows).count, state.day.entries.count)
        // One connection signs its rows once, over the first of them.
        let signed = journal.meals.flatMap(\.rows).filter { $0.signature != nil }
        XCTAssertEqual(signed.count, Set(state.day.entries.filter(\.isByAI).map(\.meal)).count)
        XCTAssertTrue(signed.allSatisfy { $0.entry.isByAI && $0.signature?.author.name == "Claude" })
        XCTAssertNil(journal.meals.first { $0.rows.isEmpty }?.kcal)
    }

    func testUnknownCaloriesAreNotZero() async throws {
        let app = await open()
        var state = try XCTUnwrap(app.day)
        XCTAssertNil(Journal.sum([]))
        for i in state.day.entries.indices { state.day.entries[i].nutrients.kcal = nil }
        XCTAssertEqual(Journal.sum(state.day.entries)?.isUnknown, true)
        XCTAssertTrue(DayNote.all(state, failure: nil).contains { if case .ai(let share) = $0 { share.kcal.isUnknown } else { false } })
    }

    /// Logged without a network on a day the server was never asked about: other entries may be there.
    func testADayTheServerWasNeverAskedAbout() async throws {
        let app = await open()
        var state = try XCTUnwrap(app.day)
        XCTAssertEqual(state.counted, state.day)
        state.loadedAt = nil
        let macros = MacroValue.all(totals: state.counted.totals, goals: state.counted.goals, incomplete: state.counted.incomplete)
        XCTAssertTrue(macros.allSatisfy { $0.eaten.certainty == .atLeast && $0.hasUnknown })
        let ruler = DayRulerLayout(state.counted)
        XCTAssertGreaterThan(ruler.hatchEnd, ruler.fillEnd)
    }

    func testNotes() async throws {
        let app = await open()
        var state = try XCTUnwrap(app.day)
        state.day.goals = nil
        let notes = DayNote.all(state, failure: "No connection.")
        XCTAssertEqual(notes, [.savedCopy(reason: "No connection."), .noTarget], "two at most, the most important first")
    }

    func testRefusedEntryIsShownAndNotCounted() async throws {
        let app = await open(.refused)
        let dinner = try XCTUnwrap(Journal(XCTUnwrap(app.day)).meals.first { $0.meal == .dinner })
        let refused = try XCTUnwrap(dinner.rows.first { $0.rejection != nil })
        XCTAssertFalse(app.day?.day.entries.contains { $0.id == refused.entry.id } ?? true)
        XCTAssertEqual(dinner.rows.filter { $0.rejection != nil }.count, 1)
    }

    func testBreakfastLikeYesterday() async throws {
        let app = await open(.emptyDay)
        let store = try XCTUnwrap(app.store), yesterday = app.today.adding(days: -1)
        let before = try await store.refreshDay(yesterday)
        let offer = try XCTUnwrap(RepeatOffer(.breakfast, from: before))
        XCTAssertEqual(offer.source, yesterday)
        let done = await app.repeatMeal(.breakfast, from: offer.source)
        XCTAssertTrue(done)
        XCTAssertEqual(app.day?.day.entries(of: .breakfast).map(\.name).joined(separator: ", "), offer.names)
        XCTAssertNotNil(app.notice, "it can be undone")
    }

    func testDraftOfAnEntry() async throws {
        let app = await open()
        let entry = try XCTUnwrap(app.day?.day.entries.first { $0.isEditedByWeight })
        var draft = EntryDraft(entry)
        XCTAssertEqual(draft.change, EntryChange())
        draft.amount.text = ""
        XCTAssertNil(draft.change, "an empty field is not a zero")
        XCTAssertNotNil(draft.problem)
        draft.amount.text = "200"
        draft.meal = .snack
        XCTAssertEqual(draft.change, EntryChange(grams: 200, meal: .snack))
        XCTAssertEqual(draft.result.grams, 200)
    }

    func testReasonOfTheConsent() async {
        var user = UserProfile(id: "1", email: "anna@example.com")
        XCTAssertEqual(ConsentReason(user), .first)
        user.termsAcceptedAt = Date()
        XCTAssertEqual(ConsentReason(user), .newTerms)
        user.healthConsentRevokedAt = Date()
        XCTAssertEqual(ConsentReason(user), .withdrawn)
    }
}
