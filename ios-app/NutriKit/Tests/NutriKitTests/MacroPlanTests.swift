import Testing
@testable import NutriKit

/// The plans give the grams of the site (plans.ts). The numbers below were printed by that file itself.
@Suite struct MacroPlanTests {
    /// kcal; then protein, fat, carbs of balanced, protein, lowcarb, keto.
    private static let site: [(kcal: Double, grams: [[Double]])] = [
        (1000, [[50, 33, 125], [75, 33, 100], [75, 50, 63], [63, 78, 13]]),
        (1200, [[60, 40, 150], [90, 40, 120], [90, 60, 75], [75, 93, 15]]),
        (1234, [[62, 41, 154], [93, 41, 123], [93, 62, 77], [77, 96, 15]]),
        (1555, [[78, 52, 194], [117, 52, 156], [117, 78, 97], [97, 121, 19]]),
        (1850, [[93, 62, 231], [139, 62, 185], [139, 93, 116], [116, 144, 23]]),
        (2000, [[100, 67, 250], [150, 67, 200], [150, 100, 125], [125, 156, 25]]),
        (2070, [[104, 69, 259], [155, 69, 207], [155, 104, 129], [129, 161, 26]]),
        (2300, [[115, 77, 288], [173, 77, 230], [173, 115, 144], [144, 179, 29]]),
        (2345, [[117, 78, 293], [176, 78, 235], [176, 117, 147], [147, 182, 29]]),
        (2450, [[123, 82, 306], [184, 82, 245], [184, 123, 153], [153, 191, 31]]),
        (2650, [[133, 88, 331], [199, 88, 265], [199, 133, 166], [166, 206, 33]]),
        (3150, [[158, 105, 394], [236, 105, 315], [236, 158, 197], [197, 245, 39]]),
        (8000, [[400, 267, 1000], [600, 267, 800], [600, 400, 500], [500, 622, 100]]),
    ]

    @Test func theGramsOfTheSite() {
        #expect(MacroPlan.allCases.map(\.rawValue) == ["balanced", "protein", "lowcarb", "keto"])
        for (kcal, grams) in Self.site {
            for (plan, expected) in zip(MacroPlan.allCases, grams) {
                let goals = plan.goals(kcal: kcal)
                #expect([goals.protein, goals.fat, goals.carbs] == expected, "\(plan) at \(kcal)")
                #expect(goals.kcal == kcal && goals.fiber == nil)
            }
        }
    }
    @Test func thePartsGiveTheWhole() {
        for plan in MacroPlan.allCases {
            #expect([Nutrient.protein, .fat, .carbs].compactMap { plan.percent(of: $0) }.reduce(0, +) == 100)
            #expect(plan.percent(of: .kcal) == nil && plan.percent(of: .fiber) == nil)
        }
    }
    @Test func fiberStaysAsItWas() {
        #expect(MacroPlan.protein.goals(kcal: 2300, fiber: 30) == Goals(kcal: 2300, protein: 173, fat: 77, carbs: 230, fiber: 30))
    }
    @Test func theChosenOne() {
        for (kcal, _) in Self.site {
            for plan in MacroPlan.allCases { #expect(MacroPlan(matching: plan.goals(kcal: kcal, fiber: 25)) == plan) }
        }
        #expect(MacroPlan(matching: Goals(kcal: 2300, protein: 173, fat: 77, carbs: 231)) == nil)
        #expect(MacroPlan(matching: Goals(kcal: 2300)) == nil && MacroPlan(matching: Goals(kcal: nil, protein: 1, fat: 1, carbs: 1)) == nil)
        #expect(MacroPlan(matching: nil) == nil)
    }
    @Test func whenAPlanIsOffered() {
        #expect(Goals(kcal: 2300).lacksMacros && Goals(kcal: 2300, protein: 0, fiber: 30).lacksMacros)
        #expect(!Goals(kcal: 2300, protein: 130).lacksMacros && !Goals(kcal: 2300, carbs: 200).lacksMacros)
        #expect(!Goals(kcal: nil).lacksMacros && !Goals(kcal: 0).lacksMacros)
    }
}
