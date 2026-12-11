import NutriKit
import XCTest
@testable import Nutri

// Pure code only (Shared/DiaryFace.swift, Shared/OpenNutri.swift): runs in Xcode and, in a temporary package, on Linux.

final class DiaryFaceTests: XCTestCase {
    private let zone = TimeZone(identifier: "Europe/Vilnius")!
    private let day = DiaryDate("2026-12-10")!

    private func at(_ hour: Int, _ minute: Int = 0, day: DiaryDate? = nil) -> Date { (day ?? self.day).moment(hour: hour, minute: minute, in: zone) }
    private func snapshot(eaten: Double? = 1750, goal: Double? = 2300, incomplete: Bool = false, fromServer: Bool = true, updated: Date) -> DiarySnapshot {
        var s = DiarySnapshot(DiaryDay(date: day, today: day, goals: goal.map { Goals(kcal: $0) }), hasServerData: fromServer,
                              timeZoneID: zone.identifier, updatedAt: updated)
        s.eatenKcal = eaten
        s.isIncomplete = incomplete
        s.scale.parts = [DayScale.Part(meal: .breakfast, kcal: eaten, isIncomplete: incomplete)] + [.lunch, .dinner, .snack].map { DayScale.Part(meal: $0, kcal: 0, isIncomplete: false) }
        return s
    }
    private func today(_ face: DiaryFace, line: UInt = #line) throws -> DiaryFace.Today {
        guard case .today(let t) = face else { XCTFail("\(face)", line: line); throw CancellationError() }
        return t
    }

    // MARK: The timeline

    func testFreshThenOldThenNewDay() throws {
        let s = snapshot(updated: at(14, 20)), line = DiaryFace.timeline(s, from: at(14, 30))
        XCTAssertEqual(line.map(\.date), [at(14, 30), at(15, 20), day.adding(days: 1).start(in: zone)])
        XCTAssertNil(try today(line[0].face).asOf)
        XCTAssertEqual(try today(line[1].face).asOf, at(14, 20))
        XCTAssertEqual(line[2].face, .newDay(goalKcal: 2300))
        XCTAssertNil(DiaryFace.nextLook(s, from: at(14, 30)), "the app says when there is something new")
    }
    func testOldDataFromTheStart() throws {
        let line = DiaryFace.timeline(snapshot(updated: at(9)), from: at(18))
        XCTAssertEqual(line.map(\.date), [at(18), day.adding(days: 1).start(in: zone)])
        XCTAssertEqual(try today(line[0].face).asOf, at(9))
    }
    func testExactlyAnHourIsOld() throws {
        let s = snapshot(updated: at(9))
        XCTAssertNil(try today(DiaryFace(s, at: at(9, 59))).asOf)
        XCTAssertEqual(try today(DiaryFace(s, at: at(10))).asOf, at(9))
    }
    func testMidnightComesBeforeTheHourIsOver() {
        let line = DiaryFace.timeline(snapshot(updated: at(23, 40)), from: at(23, 45))
        XCTAssertEqual(line.map(\.date), [at(23, 45), day.adding(days: 1).start(in: zone)], "an hour later nothing new happens")
    }
    func testYesterdayIsNeverToday() {
        let tomorrow = day.adding(days: 1), line = DiaryFace.timeline(snapshot(updated: at(20)), from: at(8, day: tomorrow))
        XCTAssertEqual(line, [DiaryFace.Moment(date: at(8, day: tomorrow), face: .newDay(goalKcal: 2300))])
    }
    /// The day changes at the midnight of the diary, wherever the phone is.
    func testMidnightOfTheProfile() {
        var s = snapshot(updated: at(14))
        s.timeZoneID = "America/New_York"
        XCTAssertEqual(DiaryFace.timeline(s, from: at(14, 1)).last?.date, day.adding(days: 1).start(in: TimeZone(identifier: "America/New_York")!))
    }
    func testWithoutSnapshot() {
        XCTAssertEqual(DiaryFace.timeline(nil, from: at(8)), [DiaryFace.Moment(date: at(8), face: .none)])
        XCTAssertEqual(DiaryFace.nextLook(nil, from: at(8)), at(8, 30))
    }

    // MARK: Honest numbers

    func testIncompleteDay() throws {
        let t = try today(DiaryFace(snapshot(incomplete: true, updated: at(14)), at: at(14)))
        XCTAssertEqual(t.headline.certainty, .atMost)
        XCTAssertEqual(t.headline.value, 550)
        XCTAssertTrue(t.ruler.hasUnknown)
    }
    /// Calories are known, the protein of one entry is not: only the protein gets its "at least".
    func testEveryMacroHasItsOwnSign() throws {
        var s = snapshot(updated: at(14))
        s.incomplete = [.protein]
        let t = try today(DiaryFace(s, at: at(14)))
        XCTAssertEqual(t.incompleteMacros, [.protein])
        XCTAssertEqual(t.headline.certainty, .exact)
        XCTAssertFalse(t.ruler.hasUnknown)
        s.hasServerData = false
        XCTAssertEqual(try today(DiaryFace(s, at: at(14))).incompleteMacros, [.protein, .fat, .carbs])
    }
    /// Logged offline on a day the server has not shown yet: there may be more on the server.
    func testDayTheServerHasNotShown() throws {
        let t = try today(DiaryFace(snapshot(fromServer: false, updated: at(14)), at: at(14)))
        XCTAssertEqual(t.headline.certainty, .atMost)
        XCTAssertTrue(t.ruler.hasUnknown)
    }
    func testCompleteDayHasNoSigns() throws {
        let t = try today(DiaryFace(snapshot(updated: at(14)), at: at(14)))
        XCTAssertEqual(t.headline.certainty, .exact)
        XCTAssertFalse(t.ruler.hasUnknown)
        XCTAssertEqual(t.incompleteMacros, [])
    }
    func testOverAndWithoutTarget() throws {
        XCTAssertEqual(try today(DiaryFace(snapshot(eaten: 2640, updated: at(14)), at: at(14))).headline.kind, .over)
        for goal in [nil, 0] as [Double?] { XCTAssertEqual(try today(DiaryFace(snapshot(goal: goal, updated: at(14)), at: at(14))).headline.kind, .eaten) }
        XCTAssertEqual(DiaryFace(snapshot(goal: 0, updated: at(14)), at: at(14, day: day.adding(days: 1))), .newDay(goalKcal: nil))
    }

    // MARK: Said aloud

    func testWordsInsteadOfSigns() {
        let words = DiaryFace(snapshot(incomplete: true, updated: at(14)), at: at(14)).spoken
        for sign in Mark.allCases { XCTAssertFalse(words.contains(sign.rawValue), words) }
    }
    func testUnknownIsSaidAndNeverZero() {
        let words = DiaryFace(snapshot(eaten: nil, incomplete: true, updated: at(14)), at: at(14)).spoken
        XCTAssertFalse(words.contains { $0.isNumber }, words)
        XCTAssertFalse(words.isEmpty)
    }
    func testOldDataAreSaidToBeOld() {
        let s = snapshot(updated: at(9))
        XCTAssertNotEqual(DiaryFace(s, at: at(9, 30)).spoken, DiaryFace(s, at: at(12)).spoken)
        XCTAssertTrue(DiaryFace(s, at: at(12)).spoken.contains(DiaryFace.time(at(9))))
    }

    // MARK: Places to open

    @MainActor
    func testAPlaceWaitsForTheApp() async {
        let routes = IntentRoutes()
        var opened: [Route] = []
        routes.open(.add(meal: nil))
        routes.open(NutriScreen.scan.route)
        routes.start { opened.append($0) }
        XCTAssertEqual(opened, [.scan(meal: nil)], "only the last one, and only once")
        routes.open(.diary(nil))
        XCTAssertEqual(opened, [.scan(meal: nil), .diary(nil)])
    }
    /// The widgets open the app with these addresses.
    func testAddressesComeBack() {
        for route in [Route.diary(nil), .add(meal: nil), .scan(meal: nil)] { XCTAssertEqual(Route(route.url, host: nil), route) }
    }
}
