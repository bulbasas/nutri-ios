// Words that more than one place needs: units, the names of meals and nutrients, and how numbers and signs are read aloud.
// The keys are the English texts; ru and lt are in ios-app/i18n.
import Foundation
import NutriKit

extension AppLanguage {
    /// The language the app is shown in: the first one of the phone (or of Settings > Apps > nutri) that the app has.
    static var app: AppLanguage { AppLanguage(preferred: Bundle.main.preferredLocalizations) }
    var locale: Locale { Locale(identifier: rawValue) }
}

extension NumberText {
    /// Numbers in the language of the app.
    static var app: NumberText { NumberText(.app) }
}

extension Meal {
    var title: String {
        switch self {
        case .breakfast: String(localized: "Breakfast")
        case .lunch: String(localized: "Lunch")
        case .dinner: String(localized: "Dinner")
        case .snack: String(localized: "Snack")
        }
    }
}

extension Nutrient {
    var title: String {
        switch self {
        case .kcal: String(localized: "Calories")
        case .protein: String(localized: "Protein")
        case .fat: String(localized: "Fat")
        case .saturatedFat: String(localized: "Saturated fat")
        case .carbs: String(localized: "Carbs")
        case .sugars: String(localized: "Sugars")
        case .fiber: String(localized: "Fibre")
        case .salt: String(localized: "Salt")
        }
    }
    /// For four names in one row: "Angliav.", "Углев.". VoiceOver still says the whole word.
    var shortTitle: String { self == .carbs ? String(localized: "carbs.short", defaultValue: "Carbs") : title }
    /// One letter for the line under a name: "P 10 · F 7 · C 40".
    var letter: String {
        switch self {
        case .protein: String(localized: "P")
        case .fat: String(localized: "F")
        case .carbs: String(localized: "C")
        default: title
        }
    }
}

extension DayHeadline {
    /// On target the number is how much over the target the day is, and the words say so: "On target: 100 kcal over".
    var onTargetLine: String { String(localized: "On target: \(NumberText.app.marked(value, certainty).text) kcal over") }
}

extension DayHeadline.Kind {
    /// The word over the number. Widgets and Siri use the same ones.
    var title: String {
        switch self {
        case .left: String(localized: "Left today")
        case .onTarget: String(localized: "On target")
        case .over: String(localized: "Over target")
        case .eaten: String(localized: "Eaten")
        }
    }
}

enum Wording {
    static var kcal: String { String(localized: "kcal") }
    static var gram: String { String(localized: "g") }
    static var milliliter: String { String(localized: "ml") }

    /// The unit of an entry as people say it. Names of portions come from the server as they are.
    static func unit(_ unit: String) -> String {
        switch unit.lowercased() {
        case "g": gram
        case "ml": milliliter
        case "serving", "meal serving", "standard serving", "small serving", "large serving", "portion": String(localized: "portion")
        default: unit
        }
    }
    /// "250 g".
    static func amount(_ amount: Double, unit: String) -> String {
        NumberText.app(amount, digits: 1) + "\u{A0}" + Self.unit(unit)
    }

    // Read aloud.

    static func spokenKcal(_ value: Double) -> String { String(localized: "\(whole(value)) kilocalories") }
    static func spokenGrams(_ value: Double) -> String {
        value == value.rounded() ? String(localized: "\(whole(value)) grams") : String(localized: "\(NumberText.app(value, digits: 1)) grams")
    }
    static func spokenAmount(_ amount: Double, unit: String) -> String {
        switch unit.lowercased() {
        case "g": spokenGrams(amount)
        case "ml" where amount == amount.rounded(): String(localized: "\(whole(amount)) millilitres")
        default: Self.amount(amount, unit: unit)
        }
    }
    /// The signs as words: "at least 72 grams", "unknown".
    static func spoken(_ number: MarkedNumber, _ unit: (Double) -> String) -> String {
        guard let value = number.value else { return String(localized: "unknown") }
        let words = unit(value)
        return switch number.certainty {
        case .exact: words
        case .estimate: String(localized: "about \(words)")
        case .atLeast: String(localized: "at least \(words)")
        case .atMost: String(localized: "at most \(words)")
        }
    }

    /// The main number of the day: "Left today: at most 550 kilocalories of 2300.", "On target, over by 100 kilocalories."
    static func spoken(_ headline: DayHeadline, goal: Double?) -> String {
        let number = spoken(NumberText.app.marked(headline.value, headline.certainty), spokenKcal)
        return switch headline.kind {
        case .left: String(localized: "Left today: \(number) of \(NumberText.app(goal))")
        case .onTarget: String(localized: "On target, over by \(number)")
        case .over: String(localized: "Over target by \(number)")
        case .eaten: String(localized: "Eaten: \(number)")
        }
    }

    /// The whole day: "Left today: 550 kilocalories of 2300. Eaten: 1750 kilocalories". `eaten` is nil when no entry knows its calories.
    static func spokenDay(eaten: Double?, goal: Double?, isIncomplete: Bool) -> String {
        let headline = DayHeadline(eaten: eaten, goal: goal, isIncomplete: isIncomplete)
        guard headline.value != nil else {
            return headline.kind.title + ": " + String(localized: "unknown") + ". " + String(localized: "Calories of the entries are unknown")
        }
        let main = spoken(headline, goal: goal)
        guard headline.kind != .eaten else { return main }
        let eatenWords = spoken(NumberText.app.marked(eaten, .sum(isIncomplete: isIncomplete)), spokenKcal)
        return main + ". " + String(localized: "Eaten: \(eatenWords)")
    }

    private static func whole(_ value: Double) -> Int { Int(max(-1e9, min(1e9, value.rounded()))) }
}
