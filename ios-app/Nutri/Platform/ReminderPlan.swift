import Foundation
import NutriKit

/// What the person has turned on in "Reminders". Everything is off until then. Times are the wall clock of the phone.
struct ReminderSettings: Codable, Hashable, Sendable {
    struct Time: Codable, Hashable, Sendable {
        var isOn = false
        var hour: Int
        var minute = 0
    }

    var breakfast = Time(hour: 9)
    var lunch = Time(hour: 13)
    var dinner = Time(hour: 19)
    var weighIn = Time(hour: 8)
    /// 1 = Monday ... 7 = Sunday, as in `DiaryDate.isoWeekday`.
    var weighInDay = 1
    /// "Do not remind me of a meal that is already logged."
    var skipsLogged = true

    var isAnyOn: Bool { breakfast.isOn || lunch.isOn || dinner.isOn || weighIn.isOn }
}

/// What the reminders have to know about today. `day` is a day of the diary: after a flight it may differ from the day on the phone.
struct ReminderToday: Hashable, Sendable {
    var day: DiaryDate
    var loggedMeals: Set<Meal> = []
    var hasWeight = false
}

/// Which notifications should be waiting. No platform in it: a candidate for NutriKit.
enum ReminderPlan {
    enum Kind: Hashable, Sendable { case meal(Meal), weight }

    struct Item: Hashable, Sendable {
        var kind: Kind
        var day: DiaryDate
        var hour: Int
        var minute: Int
        /// The same reminder has the same id in every plan, so nothing is shown twice.
        var id: String { "nutri.\(kindName).\(day)" }
        var kindName: String {
            switch kind {
            case .meal(let m): m.rawValue
            case .weight: "weight"
            }
        }
    }

    /// iOS keeps 64 waiting notifications per app. Two weeks are at most 44, so the plan never loses its far end.
    /// Single dates instead of "every day at 13:00": a repeating notification cannot skip only today. The other side of it: after two weeks
    /// without opening the app (and without a background refresh) the reminders stop by themselves.
    static let days = 14

    static func items(_ settings: ReminderSettings, today: ReminderToday?, now: Date, timeZone: TimeZone = .current) -> [Item] {
        let first = DiaryDate(now, in: timeZone)
        var items: [Item] = []
        for day in (0..<days).map(first.adding(days:)) {
            let known = day == today?.day ? today : nil
            func add(_ kind: Kind, _ time: ReminderSettings.Time, isDone: Bool) {
                guard time.isOn, !(settings.skipsLogged && isDone), day.moment(hour: time.hour, minute: time.minute, in: timeZone) > now else { return }
                items.append(Item(kind: kind, day: day, hour: time.hour, minute: time.minute))
            }
            for (meal, time) in [(Meal.breakfast, settings.breakfast), (.lunch, settings.lunch), (.dinner, settings.dinner)] {
                add(.meal(meal), time, isDone: known?.loggedMeals.contains(meal) ?? false)
            }
            if day.isoWeekday == settings.weighInDay { add(.weight, settings.weighIn, isDone: known?.hasWeight ?? false) }
        }
        return items
    }
}
