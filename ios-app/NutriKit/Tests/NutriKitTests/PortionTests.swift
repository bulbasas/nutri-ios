import Foundation
import Testing
@testable import NutriKit

/// The amount of "+" and the portions to choose from: the same numbers and words as on the website.
@Suite struct PortionTests {
    private struct Case: Decodable {
        struct Words: Decodable { let quick: String, grams: Double, start: Double, choices: [String] }
        let food: Food
        let says: [String: Words]
    }
    private func label(_ c: PortionChoice, _ food: Food, _ language: AppLanguage) -> String {
        let unit = language == .ru ? (food.basis == .ml ? "мл" : "г") : food.basis.rawValue
        return (c.name.map { $0 + " · " } ?? "") + NumberText(language)(c.grams, digits: 1) + " " + unit
    }
    /// The two use other spaces inside numbers.
    private func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ") }

    /// Foods of server 0.6.0 with what the site's portions.ts itself answered for them: every measure, alone, in plural and in fractions, own foods,
    /// products with a label, foods with a last amount.
    @Test func sameAsOnTheWebsite() throws {
        let cases = try decode([Case].self, "portions_web")
        #expect(cases.count > 100)
        var units = Set<PortionUnit>()
        for c in cases {
            units.formUnion(c.food.portions.compactMap { $0.measure?.unit })
            for (code, words) in c.says {
                let language = try #require(AppLanguage(rawValue: code)), food = c.food, name = "\(food.name), \(code)"
                let quick = food.quickAmount(language)
                #expect(quick.grams == words.grams && plain(label(quick, food, language)) == plain(words.quick), "\(name)")
                #expect(food.startAmount(language) == words.start, "\(name)")
                // The website hides the portion that weighs as much as the last time, the app counts in it.
                let last = food.lastGrams.flatMap { $0 > 0 ? Food.tidy($0) : nil }
                #expect(food.portionChoices(language).filter { $0.grams != last }.map { plain(label($0, food, language)) } == words.choices.map(plain), "\(name)")
            }
        }
        #expect(units == Set(PortionUnit.allCases))
    }

    private func food(_ portions: [FoodPortion], kcal: Double = 100, mine: Bool = false) -> Food {
        Food(id: "x", name: "x", source: mine ? .user : .usda, isMine: mine, per100: Nutrients(kcal: kcal, salt: 0), portions: portions)
    }
    private func portion(_ unit: PortionUnit?, _ grams: Double, _ count: Double = 1, text: String? = nil) -> FoodPortion {
        FoodPortion(name: "name", grams: grams, measure: PortionMeasure(count: count, unit: unit, text: text))
    }

    @Test func bordersOfAUsualPortion() {
        func grams(_ p: FoodPortion, kcal: Double = 100) -> Double { food([p], kcal: kcal).quickAmount(.ru).grams }
        #expect(grams(portion(.slice, 400)) == 400 && grams(portion(.slice, 401)) == 100)
        #expect(grams(portion(.slice, 5)) == 5 && grams(portion(.slice, 4.9)) == 100)
        #expect(grams(portion(.package, 20)) == 20 && grams(portion(.package, 19)) == 100, "a sachet")
        #expect(grams(portion(.cup, 200), kcal: 200) == 200 && grams(portion(.cup, 201), kcal: 200) == 100, "over 400 kcal")
        #expect(grams(portion(.tbsp, 14), kcal: 240) == 14 && grams(portion(.tbsp, 14), kcal: 239) == 100, "only of what is eaten by the spoon")
    }
    /// The app of this version may meet a newer server.
    @Test func anUnknownMeasureLeavesTheGrams() throws {
        let p = try JSONDecoder().decode(FoodPortion.self, from: Data(#"{"name":"2 handfuls","g":30,"count":2,"unit":"handful","text":"whole"}"#.utf8))
        #expect(p.measure == PortionMeasure(count: 2, unit: nil, text: "whole"))
        #expect(food([p]).portionChoices(.ru) == [PortionChoice(grams: 30)])
        #expect(food([p]).portionChoices(.en) == [PortionChoice(grams: 30, name: "2 handfuls")])
        #expect(food([p]).quickAmount(.ru) == PortionChoice(grams: 100))
    }
    @Test func anOlderServerStaysAsItWas() throws {
        let p = try JSONDecoder().decode(FoodPortion.self, from: Data(#"{"name":"1 cup, chopped","g":91}"#.utf8))
        var f = food([p, FoodPortion(name: "1 oz", grams: 28.35)])
        #expect(!f.hasMeasures && f.quickAmount(.ru) == PortionChoice(grams: 91) && f.startAmount(.ru) == 91)
        #expect(f.portionChoices(.ru).map(\.name) == ["1 cup, chopped", "1 oz"])
        f.lastGrams = 150
        #expect(f.quickAmount(.ru).grams == 150)
        #expect(food([]).quickAmount(.ru) == PortionChoice(grams: 100))
    }
    /// The recent foods are kept on the phone between launches, and only the name and the weight go to the server.
    @Test func keptOnThePhone() throws {
        for p in [portion(.fluidOunce, 30, 0.5, text: "x"), portion(nil, 30), FoodPortion(name: "1 cup", grams: 240)] {
            #expect(try JSONDecoder().decode(FoodPortion.self, from: JSONEncoder().encode(p)) == p)
        }
        guard case .object(let body) = FoodDraft(name: "x", portions: [portion(.slice, 28)]).body(), case .array(let sent)? = body["portions"] else {
            return #expect(Bool(false))
        }
        #expect(sent == [.object(["name": .string("name"), "g": .number(28)])])
    }
}
