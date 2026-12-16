import NutriKit

// The day of the design, for previews. No real person's data.

extension DiaryDate {
    static let sample = DiaryDate("2026-12-10") ?? DiaryDate(dayNumber: 0)
}

extension DiaryEntry {
    static let samples: [DiaryEntry] = [
        sample("1", .breakfast, "Oatmeal with milk", 250, "g", Nutrients(kcal: 268, protein: 10, fat: 7, carbs: 40)),
        sample("2", .breakfast, "Boiled egg", 2, "piece", Nutrients(kcal: 170, protein: 14, fat: 12, carbs: 1)),
        sample("3", .breakfast, "Coffee with milk", 200, "ml", Nutrients(kcal: 46, protein: 2, fat: 2, carbs: 4)),
        sample("4", .lunch, "Borsch with sour cream", 350, "g", Nutrients(kcal: 215, protein: 7, fat: 11, carbs: 21), isByAI: true),
        sample("5", .lunch, "Buckwheat with a chicken patty", 300, "g", Nutrients(kcal: 465, protein: 31, fat: 17, carbs: 46), isByAI: true),
        sample("6", .lunch, "Rye bread", 40, "g", Nutrients(kcal: 86, protein: 3, fat: 0.5, carbs: 16)),
        sample("7", .snack, "Curd snack", 45, "g", Nutrients(kcal: 180, protein: 4, fat: 10, carbs: 18)),
        sample("8", .snack, "Cabbage pie", 1, "piece", Nutrients(kcal: 320), isEstimated: true),
    ]

    /// A dish an AI has logged by its ingredients: two foods of the tables and a sauce it has estimated. Not in `samples`: the day of the
    /// design has no dinner yet.
    static let dishSample: DiaryEntry = {
        let parts = [
            DishPart(foodID: "rice", name: "Rice, cooked", grams: 150, nutrients: Nutrients(kcal: 195, protein: 4, fat: 0.4, carbs: 42),
                     micros: ["iron_mg": 0.3, "magnesium_mg": 18]),
            DishPart(foodID: "salmon", name: "Salmon, baked", grams: 120, nutrients: Nutrients(kcal: 247, protein: 26.5, fat: 14.9, carbs: 0),
                     micros: ["vitamin_d_ug": 15.6, "vitamin_b12_ug": 3.4]),
            DishPart(name: "Teriyaki sauce", grams: 30, nutrients: Nutrients(kcal: 60, protein: 1, fat: 0, carbs: 13), isEstimated: true,
                     micros: ["sodium_mg": 900]),
        ]
        return DiaryEntry(id: "9", date: .sample, meal: .dinner, name: "Salmon bowl", amount: 300, unit: "g", grams: 300,
                          nutrients: Nutrients(kcal: 502, protein: 31.5, fat: 15.3, carbs: 55), source: .mcp, isEstimated: true, loggedBy: "Claude",
                          dataSource: .dish, components: parts, microsPartial: ["sodium_mg": PartialAmount(value: 900, coverage: 0.12)])
    }()

    private static func sample(_ id: String, _ meal: Meal, _ name: String, _ amount: Double, _ unit: String, _ nutrients: Nutrients,
                               isEstimated: Bool = false, isByAI: Bool = false) -> DiaryEntry {
        DiaryEntry(id: id, date: .sample, meal: meal, name: name, amount: amount, unit: unit, grams: unit == "piece" ? nil : amount,
                   nutrients: nutrients, source: isByAI ? .mcp : .search, isEstimated: isEstimated || isByAI,
                   loggedBy: isByAI ? "Claude" : nil)
    }
}

extension DiaryDay {
    private static let sampleGoals = Goals(kcal: 2300, protein: 130, fat: 75, carbs: 260, fiber: 30)
    static let sample = DiaryDay(date: .sample, today: .sample, localTime: "19:04", entries: DiaryEntry.samples, goals: sampleGoals)
    static let emptySample = DiaryDay(date: .sample, today: .sample, localTime: "07:26", goals: sampleGoals)
}
