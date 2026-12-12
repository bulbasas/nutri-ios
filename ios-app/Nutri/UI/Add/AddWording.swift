// The words "Add" and "Recipes" share: where the food goes, which day it is, a food in one line.
import Foundation
import NutriKit

extension Meal {
    /// "to Dinner": the menu at the top of "Add".
    var asTarget: String {
        switch self {
        case .breakfast: String(localized: "to Breakfast")
        case .lunch: String(localized: "to Lunch")
        case .dinner: String(localized: "to Dinner")
        case .snack: String(localized: "to Snack")
        }
    }
    /// The main button: "Log to Dinner".
    var logTitle: String {
        switch self {
        case .breakfast: String(localized: "Log to Breakfast")
        case .lunch: String(localized: "Log to Lunch")
        case .dinner: String(localized: "Log to Dinner")
        case .snack: String(localized: "Log to Snack")
        }
    }
}

extension DiaryDate {
    /// "today", "yesterday", "Tue, December 8".
    func inWords(today: DiaryDate) -> String {
        switch days(since: today) {
        case 0: String(localized: "today")
        case -1: String(localized: "yesterday")
        case 1: String(localized: "tomorrow")
        default: DayText.title(self, today: today)
        }
    }
    /// "December 3", with the year when it is another one.
    func inWordsShort(today: DiaryDate) -> String {
        var style = Date.FormatStyle(locale: AppLanguage.app.locale, timeZone: .gmt).day().month(.wide)
        if year != today.year { style = style.year() }
        return start(in: .gmt).formatted(style)
    }
}

/// A food in one line.
enum FoodText {
    static func kcal(_ food: Food) -> MarkedNumber {
        NumberText.app.marked(food.per100.kcal, .entry(isEstimated: food.isEstimated))
    }
    /// "kcal · P 31 · F 3.6 · C 0"; for drinks "kcal per 100 ml · ...", because the list says "per 100 g" at its top.
    static func details(_ food: Food) -> String {
        let unit = food.basis == .ml ? String(localized: "kcal per 100 ml") : Wording.kcal
        return unit + " · " + EntryText.macros(food.per100)
    }
    /// "82 kcal per 100 g"
    static func energy(_ food: Food) -> String {
        let kcal = kcal(food).text
        return food.basis == .ml ? String(localized: "\(kcal) kcal per 100 ml") : String(localized: "\(kcal) kcal per 100 g")
    }
    static func amount(_ grams: Double, of food: Food) -> String { Wording.amount(grams, unit: food.basis.rawValue) }
    static func spokenAmount(_ grams: Double, of food: Food) -> String { Wording.spokenAmount(grams, unit: food.basis.rawValue) }

    /// "Chicken breast, my food, 165 kilocalories per 100 grams, Protein: 31 grams, Fat: 3.6 grams, Carbs: unknown". "My food" is what the
    /// figure in front of the name says.
    static func spoken(_ food: Food) -> String {
        let kcal = Wording.spoken(kcal(food), Wording.spokenKcal)
        var parts = [food.name]
        if food.isMine { parts.append(String(localized: "my food")) }
        parts.append(food.basis == .ml ? String(localized: "\(kcal) per 100 millilitres") : String(localized: "\(kcal) per 100 grams"))
        parts += spokenMacros(food.per100)
        return parts.joined(separator: ", ")
    }
    static func spokenMacros(_ n: Nutrients) -> [String] {
        [Nutrient.protein, .fat, .carbs].map { nutrient in
            let grams = Wording.spoken(NumberText.app.marked(n[nutrient], digits: 1), Wording.spokenGrams)
            return String(localized: "\(nutrient.title): \(grams)")
        }
    }
    /// "1 slice, 28 grams"
    static func spokenAmount(_ choice: PortionChoice, of food: Food) -> String {
        [choice.name, spokenAmount(choice.grams, of: food)].compactMap { $0 }.joined(separator: ", ")
    }

    /// The portions to choose from. A server before 0.6.0 sends only the names of the database, in English.
    static func portions(_ food: Food) -> [PortionChoice] {
        let all = food.portionChoices(.app)
        return food.hasMeasures ? all : all.map { PortionChoice(grams: $0.grams, name: databaseName($0.name ?? "")) }
    }
    /// "RACC" is the American "amount customarily consumed".
    private static func databaseName(_ name: String) -> String {
        name.isEmpty || name.uppercased().contains("RACC") ? String(localized: "portion") : Wording.unit(name)
    }
}

extension DayHeadline {
    /// "Left today 550 kcal", "On target: 100 kcal over"; nil when nobody knows the calories.
    var line: String? {
        guard value != nil else { return nil }
        return kind == .onTarget ? onTargetLine : kind.title + " " + number.text + "\u{A0}" + Wording.kcal
    }
}

extension DiaryDay {
    var headline: DayHeadline { DayHeadline(eaten: totals.kcal, goal: goals?.kcal, isIncomplete: isIncomplete(.kcal)) }
    /// The day as it will be with this food: for the ruler that moves while the amount is being chosen.
    func adding(_ new: [NewEntry]) -> DiaryDay {
        DiaryDay(date: date, today: today, localTime: localTime, timeZoneID: timeZoneID, entries: entries + new.map(\.entry), goals: goals,
                 exercises: exercises)
    }
}
