// What the widgets and Siri show and say about today, worked out from the last snapshot alone: no network, no database, no SwiftUI.
// Tested on Linux (NutriTests/DiaryFaceTests.swift).
import Foundation
import NutriKit

/// The diary as it can be shown at one moment.
enum DiaryFace: Hashable, Sendable {
    case today(Today)
    /// The snapshot is of another day: yesterday's numbers are never shown as today's, and "0 eaten" is not known either.
    case newDay(goalKcal: Double?)
    /// Signed out, the app was never opened, or the iPhone was not unlocked since it was switched on.
    case none

    struct Today: Hashable, Sendable {
        let snapshot: DiarySnapshot
        /// The time of the data when they are older than an hour; nil while they are fresh.
        let asOf: Date?

        /// Calories of some entries are unknown, or the app has not seen this day on the server: then only what was logged here offline is counted.
        var isIncomplete: Bool { snapshot.isIncomplete || !snapshot.hasServerData }
        var goal: Double? { snapshot.goalKcal.flatMap { $0 > 0 ? $0 : nil } }
        var headline: DayHeadline { DayHeadline(eaten: snapshot.eatenKcal, goal: goal, isIncomplete: isIncomplete) }
        var ruler: DayRulerLayout {
            var scale = snapshot.scale
            // The open, hatched end stands for everything that may be missing.
            if isIncomplete, !scale.parts.isEmpty { scale.parts[scale.parts.count - 1].isIncomplete = true }
            return DayRulerLayout(scale, goal: goal)
        }
        /// The macros that may be higher than the number: each by itself, and all of them when the server's entries are missing.
        var incompleteMacros: [Nutrient] { [.protein, .fat, .carbs].filter { !snapshot.hasServerData || snapshot.isPartial($0) } }
        var totals: Nutrients { Nutrients(protein: snapshot.protein, fat: snapshot.fat, carbs: snapshot.carbs) }
    }

    /// Older data get their time next to them.
    static let staleAfter: TimeInterval = 3600

    init(_ snapshot: DiarySnapshot?, at moment: Date) {
        switch DiarySnapshot.content(snapshot, at: moment) {
        case .today(let s): self = .today(Today(snapshot: s, asOf: moment.timeIntervalSince(s.updatedAt) >= Self.staleAfter ? s.updatedAt : nil))
        case .newDay(let goal): self = .newDay(goalKcal: goal.flatMap { $0 > 0 ? $0 : nil })
        case .none: self = .none
        }
    }

    // MARK: The timeline of the widgets

    struct Moment: Hashable, Sendable {
        var date: Date
        var face: DiaryFace
    }
    /// Now, then when the data become an hour old, then the midnight of the diary. Everything else that changes is drawn when the app has
    /// written a new snapshot and asked for a reload, so a widget spends none of its daily reloads on looking.
    static func timeline(_ snapshot: DiarySnapshot?, from now: Date) -> [Moment] {
        var moments = [Moment(date: now, face: DiaryFace(snapshot, at: now))]
        let later = [snapshot?.updatedAt.addingTimeInterval(staleAfter), DiarySnapshot.nextChange(snapshot, after: now)]
        for date in later.compactMap({ $0 }).filter({ $0 > now }).sorted() {
            let face = DiaryFace(snapshot, at: date)
            if face != moments.last?.face { moments.append(Moment(date: date, face: face)) }
        }
        return moments
    }
    /// When to look again although the app has said nothing. Only without a snapshot: after a restart the file opens with the first unlock,
    /// and nobody tells the widget about it. nil: never.
    static func nextLook(_ snapshot: DiarySnapshot?, from now: Date) -> Date? { snapshot == nil ? now.addingTimeInterval(30 * 60) : nil }

    // MARK: Words

    /// For Siri and VoiceOver: whole sentences, the signs as words.
    var spoken: String {
        switch self {
        case .today(let today):
            guard today.headline.value != nil else { return Self.sentences(String(localized: "The calories of today's entries are unknown"), today.asOf) }
            return Self.sentences(Wording.spoken(today.headline, goal: today.goal), today.asOf)
        case .newDay(let goal?): return String(localized: "A new day has begun. The target is \(Wording.spokenKcal(goal)). Open nutri to update.")
        case .newDay: return String(localized: "A new day has begun. Open nutri to update.")
        case .none: return String(localized: "Open nutri to see your day.")
        }
    }
    private static func sentences(_ first: String, _ asOf: Date?) -> String {
        guard let asOf else { return first + "." }
        return first + ". " + String(localized: "Data as of \(time(asOf)).")
    }
    /// "14:20", by the clock settings of the phone.
    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}

extension DiaryFace {
    func spoken(isHidden: Bool) -> String { isHidden ? String(localized: "The numbers are hidden until the iPhone is unlocked.") : spoken }

    /// The example of the widget gallery.
    static let sample: DiaryFace = {
        let now = Date(), today = DiaryDate(now, in: .current)
        var s = DiarySnapshot(DiaryDay(date: today, today: today, goals: Goals(kcal: 2300, protein: 130, fat: 75, carbs: 260)),
                              hasServerData: true, timeZoneID: TimeZone.current.identifier, updatedAt: now)
        s.eatenKcal = 1750
        s.remainingKcal = 550
        (s.protein, s.fat, s.carbs) = (72, 59, 147)
        let meals: [Double] = [484, 766, 500, 0]
        s.scale.parts = zip(Meal.allCases, meals).map { DayScale.Part(meal: $0, kcal: $1, isIncomplete: false) }
        return .today(Today(snapshot: s, asOf: nil))
    }()
}
