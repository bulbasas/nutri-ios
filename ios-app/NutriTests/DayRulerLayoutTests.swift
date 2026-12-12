import NutriKit
import XCTest
@testable import Nutri

// Pure code only (Shared/DayRulerLayout.swift, Shared/Marks.swift): runs in Xcode and, in a temporary package, on Linux.

final class DayRulerLayoutTests: XCTestCase {
    private typealias Layout = DayRulerLayout
    private typealias Part = DayRulerLayout.Part
    private let close = 1e-9

    private func layout(_ meals: [Double], goal: Double?, unknown: Bool = false) -> Layout {
        Layout(meals: meals.map { [Part($0)] }, goal: goal, hasUnknown: unknown)
    }

    // MARK: States of the design

    func testUsualDay() {
        let l = layout([484, 766, 500, 0], goal: 2300)
        XCTAssertEqual(l.maxKcal, 2300)
        XCTAssertEqual(l.goal, 1)
        XCTAssertEqual(l.fillEnd, 1750.0 / 2300, accuracy: close)
        XCTAssertEqual(l.hatchEnd, l.fillEnd)
        XCTAssertFalse(l.hasUnknown)
        XCTAssertFalse(l.isOver)
        XCTAssertEqual(l.mealEnds.count, 4)
        XCTAssertEqual(l.mealEnds[0], 484.0 / 2300, accuracy: close)
        XCTAssertEqual(l.mealEnds[3], l.mealEnds[2], "an empty meal takes no room")
    }

    func testEmptyDay() {
        let l = layout([0, 0, 0, 0], goal: 2300)
        XCTAssertEqual(l.fillEnd, 0)
        XCTAssertEqual(l.goal, 1)
        XCTAssertEqual(l.ticks.count, 24)
        XCTAssertFalse(l.hasUnknown)
    }

    func testUnknownHasAlwaysTheSameWidth() {
        for eaten in [0.0, 300, 1680, 2139, 2200, 2300, 2640, 9000] {
            let l = layout([eaten], goal: 2300, unknown: true)
            XCTAssertEqual(l.hatchEnd - l.fillEnd, Layout.unknownWidth, accuracy: close, "eaten \(eaten)")
            XCTAssertLessThanOrEqual(l.hatchEnd, 1 + close, "eaten \(eaten)")
            XCTAssertTrue(l.hasUnknown)
        }
    }

    func testUnknownNearTheTargetMovesTheTargetInside() throws {
        let l = layout([2200], goal: 2300, unknown: true)
        let goal = try XCTUnwrap(l.goal)
        XCTAssertGreaterThan(goal, l.fillEnd, "what is known is still under the target")
        XCTAssertLessThan(goal, l.hatchEnd, "with the unknown part it may be over")
        XCTAssertFalse(l.isOver)
    }

    func testOverTheTarget() throws {
        let l = layout([484, 766, 430, 960], goal: 2300)
        XCTAssertEqual(l.maxKcal, 2640)
        XCTAssertEqual(l.fillEnd, 1)
        XCTAssertEqual(try XCTUnwrap(l.goal), 2300.0 / 2640, accuracy: close)
        XCTAssertTrue(l.isOver)
    }

    /// Up to 10 % over the target the day is on target, as in Progress: not red. 2 400 of 2 300 is not, 2 600 is.
    func testRedOnlyBeyondTenPercent() throws {
        let near = layout([2400], goal: 2300)
        XCTAssertFalse(near.isOver)
        XCTAssertLessThan(try XCTUnwrap(near.goal), near.fillEnd, "the target's mark is inside the yellow")
        XCTAssertFalse(layout([2530], goal: 2300).isOver, "exactly 10 % over is still on target")
        XCTAssertTrue(layout([2600], goal: 2300).isOver)
        XCTAssertTrue(layout([2531], goal: 2300).isOver)
    }

    func testExactlyOnTarget() {
        let l = layout([2300], goal: 2300)
        XCTAssertEqual(l.fillEnd, 1)
        XCTAssertEqual(l.goal, 1)
        XCTAssertFalse(l.isOver)
    }

    func testNoTarget() {
        let l = layout([484, 766, 500], goal: nil)
        XCTAssertNil(l.goal)
        XCTAssertEqual(l.fillEnd, 1, "only the parts of the meals are shown")
        XCTAssertFalse(l.isOver)
        XCTAssertEqual(layout([100], goal: 0).goal, nil, "a target of zero is no target")
    }

    func testNothingAndNoTarget() {
        let l = layout([0, 0], goal: nil)
        XCTAssertEqual(l.fillEnd, 0)
        XCTAssertTrue(l.ticks.isEmpty)
        XCTAssertTrue(l.labels(width: 350) { _ in 20 }.isEmpty)
    }

    func testBrokenNumbersDoNotBreakTheDrawing() {
        let l = Layout(meals: [[Part(.nan), Part(-50), Part(.infinity)], [Part(100)]], goal: .nan, hasUnknown: true)
        for v in l.mealEnds + [l.fillEnd, l.hatchEnd, l.maxKcal] { XCTAssertTrue(v.isFinite) }
        XCTAssertEqual(l.eatenKcal, 100)
    }

    // MARK: Who wrote it

    func testNeighboursOfTheAIAreOneLine() {
        // Breakfast by the person; lunch: two entries of the AI, then one of the person; a snack and a dinner of the AI.
        let l = Layout(meals: [[Part(400)], [Part(200, isByAI: true), Part(300, isByAI: true), Part(100)],
                               [Part(250, isByAI: true)], [Part(250, isByAI: true)]], goal: 2000, hasUnknown: false)
        XCTAssertEqual(l.aiSpans.count, 2)
        XCTAssertEqual(l.aiSpans[0].start, 0.2, accuracy: close)
        XCTAssertEqual(l.aiSpans[0].end, 0.45, accuracy: close)
        XCTAssertEqual(l.aiSpans[1].start, 0.5, accuracy: close)
        XCTAssertEqual(l.aiSpans[1].end, 0.75, accuracy: close)
    }

    func testEntriesWithoutCaloriesDoNotBreakTheLineOfTheAI() {
        let l = Layout(meals: [[Part(200, isByAI: true), Part(0), Part(200, isByAI: true)]], goal: 1000, hasUnknown: true)
        XCTAssertEqual(l.aiSpans.count, 1)
    }

    func testOnlySumsOfMeals() {
        var scale = DayScale([])
        scale.parts = [.init(meal: .breakfast, kcal: 484, isIncomplete: false), .init(meal: .lunch, kcal: nil, isIncomplete: true),
                       .init(meal: .dinner, kcal: 500, isIncomplete: false), .init(meal: .snack, kcal: 0, isIncomplete: false)]
        let l = Layout(scale, goal: 2300)
        XCTAssertEqual(l.eatenKcal, 984)
        XCTAssertEqual(l.mealEnds[0], l.mealEnds[1])
        XCTAssertTrue(l.hasUnknown)
        XCTAssertTrue(l.aiSpans.isEmpty)
    }

    func testADayOfTheDiary() throws {
        let date = try XCTUnwrap(DiaryDate("2026-12-10"))
        func entry(_ id: String, _ meal: Meal, _ kcal: Double?, by name: String? = nil, source: EntrySource = .search) -> DiaryEntry {
            DiaryEntry(id: id, date: date, meal: meal, name: id, amount: 100, unit: "g", grams: 100, nutrients: Nutrients(kcal: kcal),
                       source: source, loggedBy: name)
        }
        let day = DiaryDay(date: date, today: date, entries: [
            entry("dinner", .dinner, 400, by: "AI", source: .mcp), entry("snack", .snack, 200), entry("unknown", .lunch, nil),
            entry("lunch", .lunch, 600, by: "Claude"), entry("breakfast", .breakfast, 300),
        ], goals: Goals(kcal: 3000))
        let l = Layout(day)
        XCTAssertEqual(l.mealEnds, [0.1, 0.3, 1300.0 / 3000, 0.5], "breakfast, lunch, dinner, snack")
        XCTAssertTrue(l.hasUnknown)
        XCTAssertEqual(l.aiSpans, [Layout.Span(start: 0.1, end: 1300.0 / 3000)], "lunch and dinner are neighbours")
        XCTAssertEqual(day.entries.filter(\.isByAI).map(\.id), ["dinner", "lunch"])
        // The widgets get the same picture from the short form of the day.
        let short = Layout(DiarySnapshot(day, hasServerData: true, timeZoneID: "Europe/Vilnius", updatedAt: Date()))
        XCTAssertEqual(short.mealEnds, l.mealEnds)
        XCTAssertEqual(short.aiSpans, l.aiSpans)
        XCTAssertEqual(short.hatchEnd, l.hatchEnd)
    }

    // MARK: Ticks and numbers

    func testTicksEvery100AndLongEvery500() {
        let ticks = layout([1000], goal: 2300).ticks
        XCTAssertEqual(ticks.filter(\.isMajor).map(\.kcal), [0, 500, 1000, 1500, 2000])
        XCTAssertEqual(ticks[1].kcal, 100)
        XCTAssertEqual(ticks.last?.kcal, 2300)
        XCTAssertEqual(ticks.last?.position ?? 0, 1, accuracy: close)
    }

    func testAVeryLongRulerTakesBiggerSteps() {
        for goal in [1000.0, 2300, 5000, 5100, 8000, 20_000, 100_000, 3_000_000] {
            let ticks = layout([0], goal: goal).ticks
            XCTAssertLessThanOrEqual(ticks.count, 61, "goal \(goal)")
            XCTAssertGreaterThanOrEqual(ticks.count, 11, "goal \(goal)")
            XCTAssertTrue(ticks.allSatisfy { $0.position >= 0 && $0.position <= 1 }, "goal \(goal)")
        }
    }

    func testNumbersUnderTheRulerAsInTheDesign() {
        // 353 points wide, about 6.5 points a digit: 2000 stands too close to the target and is left out.
        let labels = layout([1750], goal: 2300).labels(width: 353) { String(Int($0)).count == 4 ? 30 : Double(String(Int($0)).count) * 6.5 }
        XCTAssertEqual(labels.map(\.kcal), [0, 500, 1000, 1500, 2300])
        XCTAssertEqual(labels.filter(\.isGoal).map(\.kcal), [2300])
        XCTAssertEqual(labels.first?.x, 0)
        XCTAssertEqual(labels.last.map { $0.x + 30 } ?? 0, 353, accuracy: close)
    }

    func testNumbersNeverTouch() {
        for goal in [1200.0, 2000, 2010, 2300, 4990] {
            for width in [40.0, 120, 250, 353] {
                for w in [20.0, 45, 90] {
                    let labels = layout([goal * 1.2], goal: goal).labels(width: width) { _ in w }
                    for (a, b) in zip(labels, labels.dropFirst()) { XCTAssertGreaterThanOrEqual(b.x - a.x, w + 8 - close) }
                    XCTAssertEqual(labels.filter(\.isGoal).count, 1, "the target is always there")
                    XCTAssertTrue(labels.allSatisfy { $0.x >= 0 })
                }
            }
        }
    }

    /// The cuts of the dial, the same rule as on the site: scale.tsx, Dial.
    func testCuts() {
        XCTAssertEqual(Layout.cuts([0.2, 0.5, 0.75, 0.75], fill: 0.75), [0.2, 0.5], "the last meal ends where the arc does")
        XCTAssertEqual(Layout.cuts([0.02, 0.05, 0.4], fill: 0.9), [0.05, 0.4], "a piece shorter than 3 % is joined to the next one")
        XCTAssertEqual(Layout.cuts([0.5, 0.88, 0.9], fill: 0.9), [0.5])
        XCTAssertEqual(Layout.cuts([0, 0, 0, 0], fill: 0), [])
    }

    func testDividers() {
        XCTAssertEqual(Layout.dividers([0.2, 0.5, 0.75, 0.75], width: 350), [0.2, 0.5, 0.75], "an empty meal has no border of its own")
        XCTAssertEqual(Layout.dividers([0, 0.4, 1], width: 350), [0.4], "nothing at the edges")
        XCTAssertEqual(Layout.dividers([0.4, 0.405, 0.6], width: 100), [0.4, 0.6], "not closer than 4 points")
    }

    func testHatchCoversTheWholePiece() {
        let starts = Layout.hatchStarts(from: 200, to: 225, height: 30, pitch: 5)
        XCTAssertLessThanOrEqual(starts.first ?? .infinity, 200 - 30)
        XCTAssertGreaterThan((starts.last ?? 0) + 5 * 2.0.squareRoot(), 225 - close)
        XCTAssertTrue(Layout.hatchStarts(from: 10, to: 10, height: 30, pitch: 5).isEmpty)
        // The lines stand still while the piece moves.
        let moved = Layout.hatchStarts(from: 203, to: 228, height: 30, pitch: 5)
        XCTAssertTrue(moved.dropLast().allSatisfy { m in starts.contains { abs($0 - m) < 1e-6 } || m > (starts.last ?? 0) })
    }
}

final class MarksTests: XCTestCase {
    private let ru = NumberText(.ru), en = NumberText(.en)

    func testSigns() {
        XCTAssertEqual(ru.marked(1750).text, "1\u{A0}750")
        XCTAssertEqual(ru.marked(766, .estimate).text, "≈\u{A0}766")
        XCTAssertEqual(ru.marked(72, .sum(isIncomplete: true)).text, "≥\u{A0}72")
        XCTAssertEqual(ru.marked(620, .remainder(isIncomplete: true)).text, "≤\u{A0}620")
        XCTAssertEqual(en.marked(1234.56, digits: 1).text, "1,234.6")
    }

    func testUnknownIsADashAndZeroIsZero() {
        for c in [Certainty.exact, .estimate, .atLeast, .atMost] {
            XCTAssertEqual(ru.marked(nil, c).text, "—")
            XCTAssertEqual(ru.marked(nil, c).mark, .unknown)
        }
        XCTAssertEqual(ru.marked(.nan).text, "—")
        XCTAssertEqual(ru.marked(0).text, "0")
        XCTAssertNil(ru.marked(0).mark)
        XCTAssertEqual(ru.marked(0, .atLeast).text, "≥\u{A0}0", "known entries give 0, the others are unknown")
    }

    func testAtLeastWinsOverAbout() {
        XCTAssertEqual(Certainty.sum(isIncomplete: true, hasEstimates: true), .atLeast)
        XCTAssertEqual(Certainty.sum(isIncomplete: false, hasEstimates: true), .estimate)
        XCTAssertEqual(Certainty.sum(isIncomplete: false), .exact)
        XCTAssertEqual(Certainty.entry(isEstimated: true), .estimate)
    }

    func testHeadline() {
        func check(_ eaten: Double?, _ goal: Double?, _ incomplete: Bool, _ kind: DayHeadline.Kind, _ value: Double?, _ certainty: Certainty,
                   line: UInt = #line) {
            let h = DayHeadline(eaten: eaten, goal: goal, isIncomplete: incomplete)
            XCTAssertEqual(h.kind, kind, line: line)
            XCTAssertEqual(h.value, value, line: line)
            XCTAssertEqual(h.certainty, certainty, line: line)
        }
        check(1750, 2300, false, .left, 550, .exact)
        check(1680, 2300, true, .left, 620, .atMost)
        check(2640, 2300, false, .over, 340, .exact)
        check(2640, 2300, true, .over, 340, .atLeast)
        // Up to 10 % over the target: on target, calm, how much over it.
        check(2400, 2300, false, .onTarget, 100, .exact)
        check(2400, 2300, true, .onTarget, 100, .atLeast)
        check(2530, 2300, false, .onTarget, 230, .exact)
        check(2600, 2300, false, .over, 300, .exact)
        check(2300, 2300, false, .left, 0, .exact)
        check(0, 2300, false, .left, 2300, .exact)
        check(1750, nil, false, .eaten, 1750, .exact)
        check(1750, nil, true, .eaten, 1750, .atLeast)
        check(1750, 0, false, .eaten, 1750, .exact)
        // Entries are there, but none knows its calories: nothing is said about what is left.
        check(nil, 2300, true, .left, nil, .exact)
        check(nil, nil, true, .eaten, nil, .exact)
    }
}
