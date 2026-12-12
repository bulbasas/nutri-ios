import NutriKit
import XCTest
@testable import Nutri

/// The numbers of "Progress": what a chart may show, what an average may count, how the weight line goes on without a network.
final class ProgressDaysTests: XCTestCase {
    private let today = DiaryDate("2026-12-10")!

    /// Days as the server sends them: only those with entries.
    private func stats(_ days: String, goals: String = #"{"kcal":2000,"protein_g":130}"#) throws -> PeriodStats {
        let json = #"{"from":"2026-12-04","to":"2026-12-10","today":"2026-12-10","days":[\#(days)],"goals":\#(goals)}"#
        return try JSONDecoder().decode(PeriodStats.self, from: Data(json.utf8))
    }
    private func chart(_ days: String, goals: String = #"{"kcal":2000,"protein_g":130}"#, _ nutrient: Nutrient = .kcal, period: ProgressPeriod = .week, live: DiaryDay? = nil) throws -> DayChart {
        DayChart(nutrient, try stats(days, goals: goals), period: period, today: today, live: live)
    }

    func testDayWithoutEntriesIsAGapNotZero() throws {
        let chart = try chart(#"{"date":"2026-12-08","entries":3,"kcal":1900,"incomplete":[]}"#)
        XCTAssertEqual(chart.days.map(\.date), (4...10).map { DiaryDate("2026-12-\($0 < 10 ? "0" : "")\($0)") })
        XCTAssertNil(chart.days[0].value)
        XCTAssertFalse(chart.days[0].isLogged)
        XCTAssertTrue(chart.days[0].number.isUnknown)
        XCTAssertEqual(chart.days[4].value, 1900)
        XCTAssertFalse(chart.hasUnknown)
    }
    /// The charts as they were saved two days ago: what came after is not known here, and that is not "nothing eaten".
    func testDaysAfterTheSavedOnesAreNotEmpty() throws {
        let json = #"{"from":"2026-12-02","to":"2026-12-08","today":"2026-12-08","days":[{"date":"2026-12-08","entries":3,"kcal":1900,"incomplete":[]}],"goals":{"kcal":2000}}"#
        let saved = try JSONDecoder().decode(PeriodStats.self, from: Data(json.utf8))
        let chart = DayChart(.kcal, saved, period: .week, today: today)
        XCTAssertTrue(chart.hasUnloaded)
        XCTAssertEqual(chart.days.map(\.isLoaded), [true, true, true, true, true, false, false])
        XCTAssertEqual(chart.spoken(chart.days[6]), "not loaded")
        XCTAssertEqual(chart.spoken(chart.days[3]), "nothing logged")
        // Today is on the phone anyway.
        let live = DayChart(.kcal, saved, period: .week, today: today, live: .sample)
        XCTAssertEqual(live.days.map(\.isLoaded), [true, true, true, true, true, false, true])
        XCTAssertFalse(try self.chart("").hasUnloaded)
    }
    func testUnknownDayIsMarkedAndNotCounted() throws {
        let chart = try chart("""
        {"date":"2026-12-07","entries":3,"kcal":1900,"incomplete":[]},
        {"date":"2026-12-08","entries":3,"kcal":2100,"incomplete":[]},
        {"date":"2026-12-09","entries":3,"kcal":600,"incomplete":["kcal"]},
        {"date":"2026-12-10","entries":1,"kcal":300,"incomplete":[]}
        """)
        XCTAssertTrue(chart.hasUnknown)
        XCTAssertEqual(chart.days[5].number.mark, .atLeast)
        // The day that is known in part and today are left out.
        XCTAssertEqual(chart.average, 2000)
        XCTAssertEqual(chart.counted.count, 2)
    }
    func testNothingKnownOfADayWithEntries() throws {
        let chart = try chart(#"{"date":"2026-12-08","entries":2,"incomplete":["kcal"]}"#)
        XCTAssertTrue(chart.days[4].isLogged)
        XCTAssertNil(chart.days[4].value)
        XCTAssertTrue(chart.days[4].number.isUnknown)
        XCTAssertNil(chart.average)
        XCTAssertTrue(chart.hasEntries)
    }
    func testTodayComesFromThePhone() throws {
        let server = #"{"date":"2026-12-10","entries":1,"kcal":300,"incomplete":[]}"#
        let chart = try chart(server, live: .sample)
        XCTAssertEqual(chart.days.last?.value, DiaryDay.sample.totals.kcal)
        XCTAssertEqual(chart.goal, 2300)
    }
    func testOverIsOnlyForCalories() throws {
        let day = #"{"date":"2026-12-08","entries":3,"kcal":2300,"protein_g":200,"incomplete":[]},{"date":"2026-12-09","entries":3,"kcal":2200,"protein_g":90,"incomplete":[]}"#
        let calories = try chart(day), protein = try chart(day, .protein)
        XCTAssertTrue(calories.isOver(calories.days[4]))
        XCTAssertFalse(calories.isOver(calories.days[5]), "within 10 % is on target")
        XCTAssertFalse(protein.isOver(protein.days[4]))
    }
    func testPeriodsAndStepping() throws {
        let days = #"{"date":"2026-11-20","entries":3,"kcal":1900,"incomplete":[]},{"date":"2026-12-08","entries":3,"kcal":2100,"incomplete":[]}"#
        let month = try chart(days, period: .month)
        XCTAssertEqual(month.days.count, 30)
        XCTAssertEqual(try chart(days, period: .quarter).days.count, 90)
        XCTAssertEqual(month.loggedDay(after: nil, step: 1), DiaryDate("2026-12-08"))
        XCTAssertEqual(month.loggedDay(after: DiaryDate("2026-12-08"), step: -1), DiaryDate("2026-11-20"))
        XCTAssertNil(month.loggedDay(after: DiaryDate("2026-12-08"), step: 1))
    }
    /// The rings of the week: how much of the target, nothing for a day nobody knows.
    func testShareOfTheTarget() throws {
        let days = #"{"date":"2026-12-07","entries":2,"incomplete":["kcal"]},{"date":"2026-12-08","entries":3,"kcal":1500,"incomplete":[]},{"date":"2026-12-09","entries":3,"kcal":2500,"incomplete":[]}"#
        let chart = try chart(days)
        XCTAssertEqual(chart.days.map { chart.share($0) }, [nil, nil, nil, nil, 0.75, 1.25, nil])
        let free = try self.chart(days, goals: "null")
        XCTAssertEqual(free.share(free.days[4]), 1, "logged, without a target")
    }
    func testWithoutATarget() throws {
        let chart = try chart(#"{"date":"2026-12-08","entries":3,"kcal":1900,"incomplete":[]}"#, goals: "null")
        XCTAssertNil(chart.goal)
        XCTAssertFalse(chart.isOver(chart.days[4]))
        XCTAssertFalse(chart.spoken(chart.days[4]).contains("target"))
        XCTAssertEqual(chart.spoken(chart.days[0]), "nothing logged")
    }

    // MARK: Layout

    func testBarsKeepTheirPlace() throws {
        let chart = try chart("""
        {"date":"2026-12-06","entries":3,"kcal":1000,"incomplete":[]},
        {"date":"2026-12-07","entries":3,"kcal":2500,"incomplete":[]},
        {"date":"2026-12-08","entries":3,"kcal":1500,"incomplete":["kcal"]},
        {"date":"2026-12-09","entries":3,"incomplete":["kcal"]}
        """)
        let layout = DayBarsLayout(chart, size: CGSize(width: 350, height: 150), isWide: true, numberRoom: 15)
        XCTAssertEqual(layout.bars.count, 7)
        let goal = try XCTUnwrap(layout.goalY)
        for bar in layout.bars {
            XCTAssertGreaterThanOrEqual(bar.hatch?.minY ?? bar.solid.minY, 15, "room for the number")
            XCTAssertEqual(bar.solid.maxY, 150, accuracy: 0.01)
            XCTAssertGreaterThanOrEqual(150 - bar.numberLift, 15 - 0.01)
            // The line of the target never crosses a number.
            let lower = 150 - bar.numberLift, upper = lower - 15
            XCTAssertFalse(goal > upper + 0.01 && goal < lower - 0.01, "\(bar.day.date)")
        }
        // Half of the target is half as high.
        XCTAssertEqual(layout.bars[2].solid.height * 2, 150 - goal, accuracy: 0.01)
        // Over the target: only the part above the line.
        XCTAssertEqual(try XCTUnwrap(layout.bars[3].over).maxY, goal, accuracy: 0.01)
        XCTAssertNil(layout.bars[2].over)
        // Unknown: hatched above what is known, and from the ground when nothing is.
        XCTAssertEqual(layout.bars[4].hatch?.maxY, layout.bars[4].solid.minY)
        XCTAssertEqual(layout.bars[5].hatch?.maxY, 150)
        XCTAssertEqual(layout.bars[5].solid.height, 0)
        XCTAssertNil(layout.bars[0].hatch)
        XCTAssertTrue(layout.bars[6].isToday)
        XCTAssertTrue(layout.grid.isEmpty)
    }
    func testTapFindsTheNearestLoggedDay() throws {
        let chart = try chart(#"{"date":"2026-12-01","entries":3,"kcal":1900,"incomplete":[]}"#, period: .quarter)
        let layout = DayBarsLayout(chart, size: CGSize(width: 360, height: 150), isWide: false, footRoom: 7)
        // Nine days before the end at 4 points a day.
        XCTAssertEqual(layout.day(at: 322), DiaryDate("2026-12-01"))
        XCTAssertEqual(layout.day(at: 340), DiaryDate("2026-12-01"))
        XCTAssertNil(layout.day(at: 100))
        XCTAssertFalse(layout.grid.isEmpty)
    }
    func testEmptyChartDoesNotBreak() throws {
        let layout = DayBarsLayout(try chart("", goals: "null"), size: .zero, isWide: false)
        XCTAssertNil(layout.goalY)
        XCTAssertNil(layout.day(at: 0))
        XCTAssertTrue(layout.grid.isEmpty)
    }
    func testGridValuesAreRound() {
        XCTAssertEqual(DayBarsLayout.gridValues(upTo: 2640), [1000, 2000])
        XCTAssertEqual(DayBarsLayout.gridValues(upTo: 130), [50, 100])
        XCTAssertEqual(DayBarsLayout.gridValues(upTo: 0), [])
        for top in stride(from: 1.0, through: 9000, by: 37) {
            let count = DayBarsLayout.gridValues(upTo: top).count
            XCTAssertTrue((1...3).contains(count), "\(top): \(count)")
        }
    }
}

final class WeightTrendTests: XCTestCase {
    private let today = DiaryDate("2026-12-10")!
    private func day(_ ago: Int) -> DiaryDate { today.adding(days: -ago) }

    func testGoesOnByTheRuleOfTheServer() throws {
        let series = [SeriesPoint(date: day(10), value: 84, trend: 84), SeriesPoint(date: day(3), value: 83, trend: 83.48)]
        let trend = WeightTrend(series, pending: [today: .set(82)], goal: 80, today: today)
        XCTAssertEqual(trend.points.count, 3)
        // What the server has counted is not counted again.
        XCTAssertEqual(trend.points[1].trend, 83.48)
        XCTAssertEqual(trend.points[2].trend, 83.48 + (1 - pow(0.9, 3)) * (82 - 83.48), accuracy: 0.0001)
        XCTAssertTrue(trend.points[2].isWaiting)
        XCTAssertFalse(trend.points[1].isWaiting)
    }
    func testDeletedOnThePhone() {
        let series = [SeriesPoint(date: day(10), value: 84, trend: 84), SeriesPoint(date: day(3), value: 60, trend: 76)]
        let trend = WeightTrend(series, pending: [day(3): .clear], goal: nil, today: today)
        XCTAssertEqual(trend.points.map(\.kg), [84])
    }
    func testPeriodLeavesOlderWaitingWeightsOut() {
        let trend = WeightTrend([], pending: [day(200): .set(90), day(1): .set(83)], goal: nil, period: .month, today: today)
        XCTAssertEqual(trend.points.map(\.kg), [83])
    }
    func testWeeklyChangeNeedsTwoWeeks() throws {
        let short = WeightTrend([SeriesPoint(date: day(5), value: 84, trend: 84), SeriesPoint(date: today, value: 83, trend: 83.6)], goal: nil, today: today)
        XCTAssertNil(short.weeklyChange)
        let long = WeightTrend([SeriesPoint(date: day(14), value: 84, trend: 84), SeriesPoint(date: today, value: 83, trend: 83.4)], goal: nil, today: today)
        XCTAssertEqual(try XCTUnwrap(long.weeklyChange), -0.3, accuracy: 0.0001)
    }
    func testRangeShowsANearTargetAndLeavesAFarOne() {
        let points = [SeriesPoint(date: day(14), value: 84, trend: 84), SeriesPoint(date: today, value: 83, trend: 83.4)]
        let near = WeightTrend(points, goal: 80, today: today)
        XCTAssertTrue(near.range.contains(80))
        XCTAssertEqual(near.goalInRange, 80)
        let far = WeightTrend(points, goal: 60, today: today)
        XCTAssertNil(far.goalInRange)
        XCTAssertGreaterThan(far.range.lowerBound, 80)
        XCTAssertEqual(WeightTrend([], goal: 80, today: today).range, 0...1)
    }
    func testPointUnderTheFinger() {
        let trend = WeightTrend([SeriesPoint(date: day(14), value: 84, trend: 84), SeriesPoint(date: today, value: 83, trend: 83.4)], goal: nil, today: today)
        XCTAssertEqual(trend.point(near: day(12))?.kg, 84)
        XCTAssertEqual(trend.point(near: day(2))?.kg, 83)
    }
    func testInput() {
        XCTAssertEqual(WeightInput.read(" "), .empty)
        XCTAssertEqual(WeightInput.read("82,4"), .good(82.4))
        XCTAssertEqual(WeightInput.read("82.456"), .good(82.46))
        XCTAssertEqual(WeightInput.read("8"), .wrong)
        XCTAssertEqual(WeightInput.read("824"), .wrong)
        XCTAssertEqual(WeightInput.read("abc"), .wrong)
        XCTAssertTrue(WeightInput.isFar(62, from: 82))
        XCTAssertFalse(WeightInput.isFar(81, from: 82))
        XCTAssertFalse(WeightInput.isFar(62, from: nil))
    }
    func testSignedChange() {
        XCTAssertTrue(WeightTrend.signed(0.3).hasPrefix("+"))
        XCTAssertEqual(WeightTrend.signed(0.01), "0")
        XCTAssertFalse(WeightTrend.signed(-0.3).hasPrefix("+"))
    }
}

/// The words around the days on target; the rule itself is tested in NutriKit (TargetDaysTests).
final class TargetDaysTextTests: XCTestCase {
    private func days(_ list: String, goal: Double? = 2300, period: ProgressPeriod = .week, savedOn saved: String = "2026-12-10") throws -> TargetDays {
        let json = #"{"from":"2026-12-04","to":"\#(saved)","today":"\#(saved)","days":[\#(list)],"goals":null}"#
        return TargetDays(try JSONDecoder().decode(PeriodStats.self, from: Data(json.utf8)), days: period.rawValue, today: DiaryDate("2026-12-10")!, goal: goal)
    }
    private let some = """
    {"date":"2026-12-05","entries":3,"kcal":2250,"incomplete":[]},{"date":"2026-12-06","entries":3,"kcal":2640,"incomplete":[]},
    {"date":"2026-12-07","entries":3,"kcal":1950,"incomplete":["kcal"]},{"date":"2026-12-08","entries":1,"kcal":200,"incomplete":[]}
    """
    func testWhatIsCountedAndWhatIsNot() throws {
        let week = try days(some)
        XCTAssertEqual(week.onTarget.count, 1)
        XCTAssertEqual(week.ofFull, "of 2 full days on target")
        XCTAssertEqual(week.meaning, "On target: \(NumberText.app(2070)) to \(NumberText.app(2530)) kcal")
        XCTAssertEqual(week.noneOnTarget, "None of them is on target yet, \(NumberText.app(2070)) to \(NumberText.app(2530)) kcal")
        XCTAssertEqual(week.others(isNamed: true, isTodayLogged: true), "Nothing logged: Fri, Wed. Not everything logged: Mon, Tue. Today is not over yet.")
        XCTAssertEqual(try days(some, period: .month).others(isNamed: false, isTodayLogged: false), "Nothing logged: 25 days. Not everything logged: 2 days.")
    }
    func testWithoutANetwork() throws {
        let words = try days(some, savedOn: "2026-12-08").others(isNamed: true, isTodayLogged: false)
        XCTAssertEqual(words, "Nothing logged: Fri. Not everything logged: Mon. Not loaded: Tue, Wed.")
    }
    func testNothingMoreToSay() throws {
        XCTAssertNil(try days("", goal: nil).meaning)
        XCTAssertNil(try days("", goal: nil).noneOnTarget)
        let full = (4...9).map { #"{"date":"2026-12-0\#($0)","entries":3,"kcal":2300,"incomplete":[]}"# }.joined(separator: ",")
        XCTAssertNil(try days(full).others(isNamed: true, isTodayLogged: false))
        XCTAssertEqual(try days(full).onTarget.count, 6)
    }
    /// The number at the top and the average under the charts speak of the same days, and a day on target is not red.
    func testAveragesAndColoursFollowTheSameRule() throws {
        let json = #"{"from":"2026-12-04","to":"2026-12-10","today":"2026-12-10","days":[\#(some)],"goals":{"kcal":2300}}"#
        let stats = try JSONDecoder().decode(PeriodStats.self, from: Data(json.utf8))
        let chart = DayChart(.kcal, stats, period: .week, today: DiaryDate("2026-12-10")!)
        XCTAssertEqual(chart.counted.map(\.date), chart.target.full)
        XCTAssertEqual(chart.average, 2445)
        for day in chart.days where chart.target.onTarget.contains(day.date) { XCTAssertFalse(chart.isOver(day)) }
        XCTAssertTrue(chart.isOver(chart.days[2]))
    }
}

/// The screen's model with the server of the demo.
@MainActor
final class ProgressModelTests: XCTestCase {
    private func wait(for what: String, _ isDone: () -> Bool) async {
        for _ in 0..<200 where !isDone() { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(isDone(), what)
    }
    func testLoadsEverything() async throws {
        let demo = Demo(.usual)
        await demo.start(.progress)
        let model = ProgressModel()
        await model.refresh(demo.app, .week, .quarter)
        XCTAssertNotNil(model.report)
        XCTAssertNil(model.reportFailure)
        let chart = try XCTUnwrap(model.chart(.kcal, .week, today: demo.app.today))
        XCTAssertEqual(chart.days.count, 7)
        XCTAssertEqual(chart.days.last?.value, demo.app.day?.day.totals.kcal)
        XCTAssertFalse(chart.days[0].isLogged, "the empty day of the demo")
        XCTAssertEqual(chart.target.empty, [chart.days[0].date])
        XCTAssertEqual(chart.target.partly, [demo.app.today.adding(days: -1)], "a food of yesterday does not know its calories")
        XCTAssertEqual(chart.target.full.count, 4)
        XCTAssertEqual(chart.target.onTarget.count, 3)
        XCTAssertGreaterThan(try XCTUnwrap(model.trend(.quarter, today: demo.app.today)).points.count, 10)
    }
    func testOfflineShowsWhatWaits() async throws {
        let demo = Demo(.offline)
        await demo.start(.progress)
        let app = demo.app, model = ProgressModel()
        await model.refresh(app, .week, .quarter)
        XCTAssertNotNil(model.statsFailure)
        XCTAssertNil(model.chart(.kcal, .week, today: app.today), "no days: nothing is shown as zero")
        let isLogged = await app.logWeight(81.5, on: app.today)
        XCTAssertTrue(isLogged)
        await model.readPhone(app)
        XCTAssertEqual(model.pendingWeights[app.today], .set(81.5))
        XCTAssertEqual(model.lastWeight(today: app.today), 81.5)
    }
    func testTheBodyAndTheWorkoutsOfTheDemo() async throws {
        let demo = Demo(.usual)
        await demo.start(.progressBody)
        let model = ProgressModel()
        await model.refresh(demo.app, .week, .quarter)
        XCTAssertEqual(model.bodyRows.map(\.part), [.fat, .waist, .chest], "the arm was never measured: no row, not a zero")
        let series = try XCTUnwrap(model.bodyFatSeries)
        XCTAssertEqual(series.points.count, 10)
        XCTAssertEqual(series.points.last?.value, model.bodyRows.first?.value, "the row is the last measurement")
        let odd = try XCTUnwrap(series.points.first { $0.value == 27.9 })
        XCTAssertLessThan(odd.line, 25, "one odd reading of the scale does not bend the line")
        let week = try XCTUnwrap(ActivityText.numbers(model.report?.exercise))
        XCTAssertEqual(week.sessions, "3")
        XCTAssertEqual(week.minutes, "145\u{A0}min")
    }
    func testANewAccountHasNoBodyAndNoWorkouts() async throws {
        let demo = Demo(.newAccount)
        await demo.start(.progress)
        let model = ProgressModel()
        await model.refresh(demo.app, .week, .quarter)
        XCTAssertNotNil(model.report)
        XCTAssertEqual(model.bodyRows, [], "nothing measured: no card")
        XCTAssertNil(model.bodyFatSeries)
        XCTAssertNotNil(model.report?.exercise, "the card of the workouts is there")
        XCTAssertNil(ActivityText.numbers(model.report?.exercise), "and says in words that there were none")
    }
}

/// The body and the workouts of "Progress", as on the site.
final class BodyTests: XCTestCase {
    private let today = DiaryDate("2026-12-10")!

    private func report(body: String, exercise: String? = nil) throws -> ProgressReport {
        let more = exercise.map { #","exercise":\#($0)"# } ?? ""
        let json = #"{"today":"2026-12-10","weight":{"latest":null,"first":null,"goal_kg":null,"weekly_change_kg":null},"body":\#(body)\#(more)}"#
        return try JSONDecoder().decode(ProgressReport.self, from: Data(json.utf8))
    }

    func testOnlyMeasuredPartsInTheOrderOfTheSite() throws {
        let measured = try report(body: #"{"arm_cm":null,"waist_cm":{"date":"2026-12-01","value":78},"hips_cm":{"date":"2026-12-01","value":99},"bodyfat_pct":{"date":"2026-11-20","value":18.46},"chest_cm":null}"#)
        let rows = BodyRow.rows(measured.body)
        XCTAssertEqual(rows.map(\.part), [.fat, .waist], "a part never measured is no zero, and one the site does not show is not shown")
        XCTAssertEqual(rows.map(\.amount), ["18.5\u{A0}%", "78\u{A0}cm"])
        XCTAssertEqual(rows.first?.date, DiaryDate("2026-11-20"))
        let nothing = try report(body: #"{"bodyfat_pct":null,"waist_cm":null,"chest_cm":null,"arm_cm":null}"#)
        XCTAssertEqual(BodyRow.rows(nothing.body), [])
    }

    func testTheLineIsARunningMedianOfSeven() {
        let values = [20.0, 20.4, 19.8, 35.0, 20.2, 20.0, 19.6, 19.9]
        // Sent in any order: the chart goes from the oldest.
        let series = BodySeries(values.enumerated().reversed().map { SeriesPoint(date: today.adding(days: $0.offset * 3 - 30), value: $0.element) })
        XCTAssertEqual(series.points.map(\.value), values)
        XCTAssertEqual(series.points[3].value, 35, "the dot stays where it was measured")
        XCTAssertEqual(series.points[3].line, 20, "the line does not follow it")
        XCTAssertEqual(series.points[0].line, 20.2, accuracy: 1e-9, "at the edge the window is shorter")
        XCTAssertEqual(series.range, 19...36, "under 30 readings every one is in the chart, as on the site")
        XCTAssertTrue(series.canDraw)
        XCTAssertFalse(BodySeries([SeriesPoint(date: today, value: 20)]).canDraw, "one measurement makes no line")
        XCTAssertEqual(BodySeries([SeriesPoint(date: today, value: 20, trend: 19.5)]).points.first?.line, 19.5, "a trend of the server comes first")
    }

    func testAnOddReadingAmongManyStaysOnTheEdge() {
        var points = (0..<49).map { SeriesPoint(date: today.adding(days: -$0), value: 20 + Double($0 % 3) * 0.2) }
        points.append(SeriesPoint(date: today.adding(days: -60), value: 48))
        let series = BodySeries(points)
        XCTAssertEqual(series.points.first?.date, today.adding(days: -60))
        XCTAssertEqual(series.range, 19...21, "2 % of the readings on each side do not stretch the chart")
        XCTAssertEqual(series.inside(48), 21)
        XCTAssertEqual(series.point(near: today.adding(days: -58))?.value, 48)
    }

    func testWorkoutsOfTheWeek() throws {
        let none = try report(body: "{}", exercise: #"{"week_kcal":0,"week_minutes":0,"week_sessions":0}"#)
        XCTAssertNotNil(none.exercise)
        XCTAssertNil(ActivityText.numbers(none.exercise), "no workouts: said in words, not as three zeros")
        let some = try report(body: "{}", exercise: #"{"week_kcal":860.4,"week_minutes":145,"week_sessions":3}"#)
        let week = try XCTUnwrap(ActivityText.numbers(some.exercise))
        XCTAssertEqual([week.sessions, week.minutes, week.kcal], ["3", "145\u{A0}min", "860\u{A0}kcal"])
        XCTAssertNil(ActivityText.numbers(try report(body: "{}").exercise), "a server without workouts: no card")
        let part = try report(body: "{}", exercise: #"{"week_kcal":300,"week_minutes":30,"week_sessions":3,"week_kcal_known":0,"week_minutes_known":1}"#)
        let partWeek = try XCTUnwrap(ActivityText.numbers(part.exercise))
        XCTAssertEqual([partWeek.minutes, partWeek.kcal], ["≥\u{A0}30\u{A0}min", "—"], "a session without its time is not 0 minutes")
    }
}
