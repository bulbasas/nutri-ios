// The day as the diary shows it: the meals with their rows, who has written what, what the numbers do not say. No SwiftUI here: tested without
// a phone.
import Foundation
import NutriKit

struct Journal: Hashable {
    struct Row: Hashable, Identifiable {
        var entry: DiaryEntry
        var status: RowContent.Status = .saved
        /// The server has refused a change of this entry: "Retry" and "Delete" need it.
        var rejection: UUID?
        /// Stands over the first row of what one AI connection has written in a row.
        var signature: Signature?

        var id: String { (rejection?.uuidString ?? "") + entry.id }
        var content: RowContent { RowContent(entry, status: status) }
    }
    /// "◆ logged by Claude at 13:12 · estimate"
    struct Signature: Hashable {
        var author: Authorship
        var isEstimate: Bool
    }
    struct MealPart: Hashable, Identifiable {
        var meal: Meal
        /// nil: nothing is logged.
        var kcal: MarkedNumber?
        var rows: [Row]
        var id: Meal { meal }
    }

    /// Breakfast, lunch, dinner, snack. Always four.
    let meals: [MealPart]
    var isEmpty: Bool { meals.allSatisfy(\.rows.isEmpty) }
    /// For the animation of rows that come and go.
    var rowIDs: [String] { meals.flatMap(\.rows).map(\.id) }

    init(_ state: DayState, timeZone: TimeZone = .current) {
        let shown = Set(state.day.entries.map(\.id))
        let refused = state.rejected.filter { $0.entry != nil }
        meals = Meal.allCases.map { meal in
            var rows = state.day.entries(of: meal).map { entry -> Row in
                if let no = refused.first(where: { $0.entry?.id == entry.id }) {
                    return Row(entry: entry, status: .refused(ErrorText.text(no.error)), rejection: no.id)
                }
                return Row(entry: entry, status: state.pendingEntryIDs.contains(entry.id) ? .waiting : .saved)
            }
            Self.sign(&rows, timeZone)
            // What the server has not taken at all: after the rest, outside the sums.
            for no in refused {
                guard let entry = no.entry, entry.meal == meal, entry.date == state.day.date, !shown.contains(entry.id) else { continue }
                rows.append(Row(entry: entry, status: .refused(ErrorText.text(no.error)), rejection: no.id))
            }
            return MealPart(meal: meal, kcal: Self.sum(state.day.entries(of: meal)), rows: rows)
        }
    }

    /// Puts one signature over neighbours by the same connection. The time is there only when it is the same for all of them.
    private static func sign(_ rows: inout [Row], _ timeZone: TimeZone) {
        var start = 0
        while start < rows.count {
            guard let author = Authorship(rows[start].entry, in: timeZone) else {
                start += 1
                continue
            }
            var end = start, isSameTime = true
            while end < rows.count, let next = Authorship(rows[end].entry, in: timeZone), next.name == author.name {
                isSameTime = isSameTime && next.time == author.time
                end += 1
            }
            // A dish with one estimated sauce is no estimate as a whole.
            rows[start].signature = Signature(author: Authorship(name: author.name, time: isSameTime ? author.time : nil),
                                              isEstimate: rows[start..<end].allSatisfy(\.entry.isWholeGuess))
            start = end
        }
    }

    /// nil: no entries. "—": none of them knows its calories.
    static func sum(_ entries: [DiaryEntry]) -> MarkedNumber? {
        guard !entries.isEmpty else { return nil }
        let sum = NutritionMath.sum(entries.map(\.nutrients))
        return NumberText.app.marked(sum.totals.kcal, .sum(isIncomplete: sum.incomplete.contains(.kcal), hasEstimates: entries.contains(where: \.isEstimated)))
    }
}

extension DiaryDay {
    /// The page of the day shows "≥", "≤" or "≈": in the dial, the macros, a sum of a meal or a row. Pass `DayState.counted`.
    var showsSigns: Bool {
        incomplete.contains { [.kcal, .protein, .fat, .carbs].contains($0) } || entries.contains(where: \.isEstimated)
    }
}

extension DayState {
    /// The day for its totals. The server was never asked about it: only what was logged on this phone is here, and every total is at least this
    /// much, the macros too. The widgets say the same (`DiaryFace.Today`).
    var counted: DiaryDay {
        guard loadedAt == nil else { return day }
        var day = day
        day.incomplete = Nutrient.allCases
        return day
    }
}

/// What stands under the ruler: what the numbers do not say. The most important first; the screen shows two at most.
enum DayNote: Hashable {
    /// The server could not be asked; the last saved copy is shown.
    case savedCopy(reason: String)
    case noTarget
    case ai(AIShare)
    /// Entries without calories, or, when all calories are known, without protein, fat or carbs.
    case unknownCalories(Int)
    case unknownMacros(Int)
    case pastDay

    struct AIShare: Hashable {
        /// nil: several connections, or it is not known which one.
        var name: String?
        var kcal: MarkedNumber
        var count: Int
        /// "lunch, 13:12"; nil when the entries are in several meals.
        var place: String?
        /// Where the diary scrolls to.
        var firstMeal: Meal
    }

    /// - Parameter offersBegin: the card "Your daily target" is on the page; "Set a target" comes back when it is closed.
    static func all(_ state: DayState, failure: String?, timeZone: TimeZone = .current, offersBegin: Bool = false) -> [DayNote] {
        let day = state.day
        var notes: [DayNote] = []
        if let failure, state.loadedAt != nil { notes.append(.savedCopy(reason: failure)) }
        if (day.goals?.kcal ?? 0) <= 0, !offersBegin { notes.append(.noTarget) }
        if let share = aiShare(day.entries, timeZone) { notes.append(.ai(share)) }
        let noCalories = day.entries.filter { $0.nutrients.kcal == nil }.count
        let noMacros = day.entries.filter { entry in [Nutrient.protein, .fat, .carbs].contains { entry.nutrients[$0] == nil } }.count
        if noCalories > 0 { notes.append(.unknownCalories(noCalories)) } else if noMacros > 0 { notes.append(.unknownMacros(noMacros)) }
        if day.date < day.today { notes.append(.pastDay) }
        return Array(notes.prefix(2))
    }

    private static func aiShare(_ entries: [DiaryEntry], _ timeZone: TimeZone) -> AIShare? {
        let mine = entries.filter(\.isByAI)
        guard let first = mine.first else { return nil }
        let authors = Set(mine.compactMap { Authorship($0, in: timeZone) })
        let names = Set(authors.map(\.name)), times = Set(authors.map(\.time)), meals = Set(mine.map(\.meal))
        let sum = NutritionMath.sum(mine.map(\.nutrients))
        var place: String?
        if meals.count == 1 {
            place = first.meal.title.lowercased(with: AppLanguage.app.locale)
            if times.count == 1, let time = times.first ?? nil { place! += ", " + time }
        }
        return AIShare(name: names.count == 1 ? names.first ?? nil : nil,
                       kcal: NumberText.app.marked(sum.totals.kcal, .sum(isIncomplete: sum.incomplete.contains(.kcal))),
                       count: mine.count, place: place, firstMeal: Meal.allCases.first { meals.contains($0) } ?? first.meal)
    }
}

/// "Like yesterday": what would be copied, before it is copied.
struct RepeatOffer: Hashable {
    var meal: Meal
    var source: DiaryDate
    /// "Oatmeal with milk, boiled egg, coffee"
    var names: String
    var kcal: MarkedNumber

    /// nil: the meal was empty on that day, or the day is not known.
    init?(_ meal: Meal, from state: DayState?) {
        guard let day = state?.day, let sum = Journal.sum(day.entries(of: meal)) else { return nil }
        self.meal = meal
        source = day.date
        names = day.entries(of: meal).map(\.name).joined(separator: ", ")
        kcal = sum
    }
}

/// Days in words.
enum DayText {
    /// "Today", "Yesterday", "Tomorrow", else "Wed, 9 December".
    /// - Parameter isShort: "9 Dec", for a large title in a large text size: it has a single line.
    static func title(_ date: DiaryDate, today: DiaryDate, isShort: Bool = false) -> String {
        switch date.days(since: today) {
        case 0: String(localized: "Today")
        case -1: String(localized: "Yesterday")
        case 1: String(localized: "Tomorrow")
        default: format(date, isShort ? .dateTime.day().month(.abbreviated) : .dateTime.weekday(.abbreviated).day().month(.wide))
        }
    }
    /// "Thursday, 10 December", with the year when it is another one.
    static func long(_ date: DiaryDate, today: DiaryDate) -> String {
        let style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
        return format(date, date.year == today.year ? style : style.year())
    }
    /// "Thu, 10 December": under the small title of the bar, where the whole weekday may not fit.
    static func compact(_ date: DiaryDate, today: DiaryDate) -> String {
        let style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.wide)
        return format(date, date.year == today.year ? style : style.year())
    }
    /// What VoiceOver says when another day opens: "Yesterday, Wednesday, 9 December"; a farther day only by its date.
    static func spoken(_ date: DiaryDate, today: DiaryDate) -> String {
        abs(date.days(since: today)) <= 1 ? title(date, today: today) + ", " + long(date, today: today) : long(date, today: today)
    }
    private static func format(_ date: DiaryDate, _ style: Date.FormatStyle) -> String {
        var style = style.locale(AppLanguage.app.locale)
        let zone = TimeZone(secondsFromGMT: 0) ?? .current
        style.timeZone = zone
        return date.moment(hour: 12, in: zone).formatted(style)
    }
}
