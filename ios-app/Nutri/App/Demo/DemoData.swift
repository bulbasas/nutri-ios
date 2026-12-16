#if DEBUG
import Foundation
import NutriKit

/// Made-up data in three languages for previews, UI tests and screenshots: the day of the design, three months of
/// weight and two weeks of diary before it. No real person, no brands.
struct DemoData: Sendable {
    let language: AppLanguage
    let today: DiaryDate
    let timeZone = TimeZone(identifier: "Europe/Vilnius") ?? .current
    let goals = Goals(kcal: 2300, protein: 130, fat: 75, carbs: 260, fiber: 30)

    private func text(_ en: String, _ ru: String, _ lt: String) -> String {
        switch language {
        case .en: en
        case .ru: ru
        case .lt: lt
        }
    }

    var me: Me {
        Me(user: UserProfile(id: "demo", email: "anna@example.com", language: language, timeZoneID: timeZone.identifier, sex: .female, birthYear: 1990,
                             heightCm: 170, activity: 1.5, goalWeightKg: 64), aiEnabled: true)
    }

    // MARK: The AI

    /// The evening of the demo.
    var now: Date { today.moment(hour: 19, minute: 4, in: timeZone) }

    var connection: [String: Any] {
        ["id": "c1", "kind": "oauth", "name": "Claude", "scopes": "food:read food:write", "created_at": "2026-11-20T08:00:00Z",
         "last_used_at": "2026-12-10T11:12:00Z"]
    }
    /// What the server keeps about the changes: the newest first, without the food.
    var audit: [[String: Any]] {
        func row(_ id: Int, _ action: String, _ ago: Int, _ hour: Int, _ minute: Int, by connection: String? = "Claude") -> [String: Any] {
            let at = ISO8601DateFormatter().string(from: today.adding(days: -ago).moment(hour: hour, minute: minute, in: timeZone))
            return ["id": String(id), "action": action, "at": at, "connection": connection ?? NSNull()]
        }
        return [
            row(6, "log_food", 0, 13, 12), row(5, "log_food", 1, 13, 5), row(4, "update_entry", 2, 13, 31), row(3, "log_food", 2, 13, 5),
            row(2, "save_recipe", 7, 18, 0), row(1, "connect_ai", 20, 10, 0, by: nil),
        ]
    }

    // MARK: In words, and a label

    /// Three foods of the demo: "add-phrase" takes them apart.
    var phrase: String { text("200 g cottage cheese and a banana, coffee with milk", "200 г творога и банан, кофе с молоком", "200 g varškės ir bananas, kava su pienu") }

    /// The nutrition table of a pack of oat flakes, as the phone reads it.
    var label: [OCRLine] {
        let rows = [
            (text("Nutrition", "Пищевая ценность", "Maistinė vertė"), "100 g"),
            (text("Energy", "Энергетическая ценность", "Energinė vertė"), text("1546 kJ / 366 kcal", "1546 кДж / 366 ккал", "1546 kJ / 366 kcal")),
            (text("Fat", "Жиры", "Riebalai"), "7 g"),
            (text("of which saturates", "из них насыщенные", "iš kurių sočiųjų riebalų rūgščių"), "1.3 g"),
            (text("Carbohydrate", "Углеводы", "Angliavandeniai"), "58 g"),
            (text("of which sugars", "из них сахара", "iš kurių cukrų"), "1 g"),
            (text("Fibre", "Клетчатка", "Skaidulinės medžiagos"), "10 g"),
            (text("Protein", "Белки", "Baltymai"), "13 g"),
            (text("Salt", "Соль", "Druska"), "0.02 g"),
        ]
        return rows.enumerated().flatMap { i, row in
            let y = 0.1 + 0.08 * Double(i)
            return [OCRLine(text: row.0, box: CGRect(x: 0.05, y: y, width: 0.45, height: 0.05)),
                    OCRLine(text: row.1, box: CGRect(x: 0.6, y: y, width: 0.3, height: 0.05))]
        }
    }

    // MARK: Foods, per 100 g or ml

    /// Of the cottage cheese: what "scan-product" shows.
    static let barcode = "4770000000013"
    /// "food-card": the demo server finds the baked salmon by it, a food of the tables with its whole composition. The salmon itself has no code.
    static let cardCode = "4770000000037"

    var foods: [Food] {
        [
            food("porridge", text("Oatmeal with milk", "Овсянка на молоке", "Avižinė košė su pienu"), [107, 4, 2.8, 1.2, 16, 3.2, 1.7, 0.1], 250),
            food("egg", text("Boiled egg", "Яйцо варёное", "Virtas kiaušinis"), [155, 12.6, 10.6, 3.3, 1.1, 1.1, 0, 0.3], 110,
                 portions: [portion("1 large", 55, .large), portion("1 cup, chopped", 136, .cup, "chopped")]),
            food("coffee", text("Coffee with milk", "Кофе с молоком", "Kava su pienu"), [23, 1.2, 0.9, 0.55, 2.4, 2.4, 0, 0.04], 200, isDrink: true),
            food("buckwheat", text("Buckwheat", "Гречка", "Grikiai"), [92, 3.4, 0.6, 0.1, 19.9, 0.9, 2.7, 0.01], 180),
            food("patty", text("Chicken patty", "Куриная котлета", "Vištienos kotletas"), [221, 18, 13, 3.4, 8, 0.6, 0.4, 0.9], 120, isMine: true),
            food("rye", text("Rye bread", "Ржаной хлеб", "Ruginė duona"), [215, 7, 1.3, 0.2, 41, 3, 6, 1.1], 40,
                 portions: [portion("1 slice", 40, .slice)]),
            food("curd", text("Cottage cheese", "Зернёный творог", "Grūdėta varškė"), [98, 11, 4.3, 1.7, 3.4, 2.7, 0, 0.8], 200, barcode: Self.barcode,
                 portions: [portion("1 package", 200, .package), portion("2 tbsp", 30, .tbsp, count: 2)]),
            food("salmon", text("Baked salmon", "Лосось запечённый", "Kepta lašiša"), [206, 22.1, 12.4, 2.4, 0, 0, 0, 0.15], 160),
            food("banana", text("Banana", "Банан", "Bananas"), [89, 1.1, 0.3, 0.1, 20.2, 12.2, 2.6, 0], 130),
            food("apple", text("Apple", "Яблоко", "Obuolys"), [52, 0.3, 0.2, 0, 11.4, 10.4, 2.4, 0], 180),
            food("bar", text("Glazed curd bar", "Глазированный сырок", "Glaistytas varškės sūrelis"), [397, 8, 25, 16, 35, 32, nil, 0.1], 45,
                 barcode: "4770000000020", isMine: true),
            food("jam", text("Grandma's jam", "Бабушкино варенье", "Močiutės uogienė"), [], 30, isMine: true),
            // Never eaten: only the search finds them, and they are offered by a usual portion.
            food("toast", text("Wheat bread", "Хлеб пшеничный", "Kvietinė duona"), [266, 8.9, 3.3, 0.7, 47, 5.3, 2.7, 1.2], nil,
                 portions: [portion("1 oz", 28, .oz), portion("1 slice", 28, .slice)]),
            food("roll", text("Bread without gluten", "Хлеб без глютена", "Duona be glitimo"), [249, 4.4, 4.9, 0.6, 45, 5.1, 4.9, 1.1], nil,
                 portions: [portion("1 medium", 60, .medium)]),
        ]
    }
    /// Packaged products of the shops that the database finds only when asked for them by words (`off=1`), as Open Food Facts gives them.
    var shopFoods: [Food] {
        [food("kefir", text("Kefir (Dvaro)", "Кефир (Dvaro)", "Kefyras (Dvaro)"), [57, 3, 2.5, 1.6, 4.4, 4.4, nil, 0.1], nil, barcode: "4770000000044", isDrink: true)]
    }
    /// What "add-search" looks for.
    var searchWord: String { text("bread", "хлеб", "duona") }
    private func portion(_ name: String, _ grams: Double, _ unit: PortionUnit, _ words: String? = nil, count: Double = 1) -> FoodPortion {
        FoodPortion(name: name, grams: grams, measure: PortionMeasure(count: count, unit: unit, text: words))
    }
    /// - Parameter grams: the last amount; nil: the food is not among the recent ones.
    private func food(_ id: String, _ name: String, _ values: [Double?], _ grams: Double?, barcode: String? = nil, portions: [FoodPortion] = [],
                      isMine: Bool = false, isDrink: Bool = false) -> Food {
        // Packs come from Open Food Facts, plain foods from the tables; the words are the server's (sources.ts there).
        let isPack = barcode != nil
        return Food(id: "food-" + id, name: name, source: isMine ? .user : isPack ? .openFoodFacts : .usda, isMine: isMine, barcode: barcode, basis: isDrink ? .ml : .g,
                    per100: nutrients(values), portions: portions, attribution: isMine ? nil : isPack ? "Open Food Facts (ODbL)" : "USDA FoodData Central (CC0)",
                    timesLogged: grams == nil ? nil : 12, lastGrams: grams)
    }
    /// kcal, protein, fat, saturated fat, carbs, sugars, fiber, salt.
    private func nutrients(_ v: [Double?]) -> Nutrients {
        func at(_ i: Int) -> Double? { i < v.count ? v[i] : nil }
        return Nutrients(kcal: at(0), protein: at(1), fat: at(2), saturatedFat: at(3), carbs: at(4), sugars: at(5), fiber: at(6), salt: at(7))
    }

    // MARK: Recipes

    var recipes: [Recipe] {
        let bowl = [item("salmon", 400), item("buckwheat", 500), item("curd", 150)]
        let toast = [item("rye", 160), item("egg", 220), item("curd", 120)]
        return [
            recipe("bowl", text("Salmon and buckwheat bowl", "Боул с лососем и гречкой", "Dubenėlis su lašiša ir grikiais"), bowl, servings: 3, by: "Claude",
                   text("1. Boil the buckwheat.\n2. Bake the salmon at 200 °C for 12 minutes.\n3. Put everything into bowls.",
                        "1. Отварите гречку.\n2. Запеките лосось при 200 °C, 12 минут.\n3. Разложите всё по тарелкам.",
                        "1. Išvirkite grikius.\n2. Lašišą kepkite 200 °C orkaitėje 12 minučių.\n3. Viską sudėkite į dubenėlius.")),
            recipe("toast", text("Rye toast with egg", "Тост с яйцом", "Skrebutis su kiaušiniu"), toast, servings: 2, by: nil,
                   text("1. Toast the bread.\n2. Put the cheese and the eggs on it.", "1. Поджарьте хлеб.\n2. Выложите творог и яйца.",
                        "1. Paskrudinkite duoną.\n2. Uždėkite varškę ir kiaušinius.")),
        ]
    }
    private func item(_ id: String, _ grams: Double) -> Recipe.Item {
        let food = foods.first { $0.id == "food-" + id }
        return Recipe.Item(foodID: food?.id, name: food?.name ?? id, grams: grams, nutrients: NutritionMath.scale(food?.per100 ?? Nutrients(), quantity: grams))
    }
    private func recipe(_ id: String, _ name: String, _ items: [Recipe.Item], servings: Double, by author: String?, _ how: String) -> Recipe {
        let weight = items.reduce(0) { $0 + $1.grams }, total = NutritionMath.sum(items.map(\.nutrients)).totals
        return Recipe(id: Self.recipeID(id), name: name, servings: servings, yieldGrams: weight, per100: total.mapKnown { _, v in v / weight * 100 },
                      instructions: how, items: items, loggedBy: author, createdAt: today.adding(days: -7).moment(hour: 18, in: timeZone))
    }
    /// The server's ids are UUIDs, and links to recipes need one.
    static func recipeID(_ name: String) -> String { name == "bowl" ? "00000000-0000-4000-8000-000000000001" : "00000000-0000-4000-8000-000000000002" }

    // MARK: The diary

    /// The last two weeks. Today has no dinner yet, and of a slice of cake only the calories are known, as on the landing; yesterday has a food that
    /// does not know even those (an assistant can save such a one, the forms of the app cannot).
    var entries: [DiaryEntry] { todayEntries + (1...14).flatMap(pastDay) }

    private var todayEntries: [DiaryEntry] {
        [
            entry("t1", 0, .breakfast, "porridge", 250, hour: 8, minute: 5),
            entry("t2", 0, .breakfast, "egg", 110, hour: 8, minute: 5),
            entry("t3", 0, .breakfast, "coffee", 200, hour: 8, minute: 6),
            quick("t4", 0, text("Borscht with sour cream", "Борщ со сметаной", "Barščiai su grietine"), 350, [215, 7, 11, nil, 21], hour: 13, minute: 12),
            dish,
            entry("t6", 0, .lunch, "rye", 40, hour: 13, minute: 20),
            entry("t7", 0, .snack, "bar", 45, hour: 16, minute: 30),
            cake,
        ]
    }
    /// A dish the AI has logged by its ingredients (server 0.10): two foods of the diary and a sauce it has estimated. Its numbers are their sum.
    private var dish: DiaryEntry {
        func part(_ food: String, _ grams: Double) -> DishPart {
            let f = foods.first { $0.id == "food-" + food } ?? foods[0]
            return DishPart(foodID: f.id, name: f.name, grams: grams, nutrients: NutritionMath.scale(f.per100, quantity: grams))
        }
        let sauce = DishPart(name: text("Teriyaki sauce", "Соус терияки", "Teriyaki padažas"), grams: 30,
                             nutrients: nutrients([27, 1.8, 0, 0, 4.7, 4.3, 0, 2.9]), isEstimated: true)
        // The patty, one's own food, has no vitamins: they are "at least", and the energy that knows them stays over 0.6 of the day. The sauce
        // keeps the day over the limit of sodium.
        let parts = [part("buckwheat", 250), part("patty", 70), sauce], sum = NutritionMath.sum(parts.map(\.nutrients))
        var total = sum.totals
        for n in sum.incomplete { total[n] = nil }
        let weight = parts.reduce(0) { $0 + $1.grams }
        return DiaryEntry(id: "t5", date: today, meal: .lunch, name: text("Buckwheat with a chicken patty", "Гречка с куриной котлетой", "Grikiai su vištienos kotletu"),
                          amount: weight, unit: "g", grams: weight, nutrients: total, source: .mcp, isEstimated: true, loggedBy: "Claude",
                          createdAt: today.moment(hour: 13, minute: 12, in: timeZone), dataSource: .dish, components: parts)
    }
    /// Logged by "Quick": what is left empty is unknown.
    private var cake: DiaryEntry {
        DiaryEntry(id: "t8", date: today, meal: .snack, name: text("Colleague’s cake", "Торт у коллеги", "Kolegės tortas"), amount: 1, unit: "serving", grams: nil,
                   nutrients: Nutrients(kcal: 320), createdAt: today.moment(hour: 17, minute: 10, in: timeZone))
    }
    private func pastDay(_ ago: Int) -> [DiaryEntry] {
        // The person forgot the diary one day.
        if ago == 6 { return [] }
        let more = Double((ago * 37) % 5) * 22
        // Days around the target of 2300 kcal: some on it, one well over, yesterday with a food that does not know its calories.
        let share = [1.45, 1.16, 1.22, 1.36, 1.47][ago % 5]
        func grams(_ usual: Double) -> Double { (usual * share / 5).rounded() * 5 }
        let curry: [Double?] = [640 + more, 38, 21, nil, 72].map { value in value.map { ($0 * share).rounded() } }
        var day = [
            entry("p\(ago)a", ago, .breakfast, ago.isMultiple(of: 2) ? "porridge" : "curd", grams(220 + more), hour: 8, minute: 10),
            entry("p\(ago)b", ago, .breakfast, "coffee", 200, hour: 8, minute: 12),
            quick("p\(ago)c", ago, text("Chicken curry with rice", "Курица карри с рисом", "Vištienos karis su ryžiais"), grams(420), curry, hour: 13, minute: 5),
            entry("p\(ago)d", ago, .dinner, "salmon", grams(160 + more), hour: 19, minute: 20),
            entry("p\(ago)e", ago, .dinner, "buckwheat", grams(200), hour: 19, minute: 21),
            entry("p\(ago)f", ago, .snack, ago.isMultiple(of: 3) ? "banana" : "apple", grams(170), hour: 16, minute: 40),
        ]
        if ago == 1 { day.append(entry("p1g", 1, .snack, "jam", 30, hour: 16, minute: 45)) }
        return day
    }
    private func entry(_ id: String, _ ago: Int, _ meal: Meal, _ food: String, _ grams: Double, hour: Int, minute: Int) -> DiaryEntry {
        let date = today.adding(days: -ago), f = foods.first { $0.id == "food-" + food } ?? foods[0]
        return DiaryEntry(id: id, date: date, meal: meal, name: f.name, amount: grams, unit: f.basis.rawValue, grams: grams, foodID: f.id,
                          nutrients: NutritionMath.scale(f.per100, quantity: grams), source: .search,
                          createdAt: date.moment(hour: hour, minute: minute, in: timeZone))
    }
    /// A lunch the AI has logged.
    private func quick(_ id: String, _ ago: Int, _ name: String, _ grams: Double, _ values: [Double?], hour: Int, minute: Int) -> DiaryEntry {
        let date = today.adding(days: -ago)
        return DiaryEntry(id: id, date: date, meal: .lunch, name: name, amount: grams, unit: "g", grams: grams, nutrients: nutrients(values), source: .mcp,
                          isEstimated: true, loggedBy: "Claude", createdAt: date.moment(hour: hour, minute: minute, in: timeZone))
    }

    // MARK: Weight

    /// Three months, every third day, slowly down with small waves.
    var weights: [WeightPoint] {
        stride(from: 90, through: 0, by: -3).map { ago in
            let trend = 66.4 + Double(ago) * 0.035, wave = [0.3, -0.2, 0.1, -0.4, 0.2][(ago / 3) % 5]
            return WeightPoint(date: today.adding(days: -ago), kg: NutritionMath.round(trend + wave, digits: 1), trend: NutritionMath.round(trend, digits: 2))
        }
    }
    /// Body fat from the scale, every ten days; one reading is off, as scales do, and the line does not follow it.
    var bodyFat: [SeriesPoint] {
        stride(from: 90, through: 0, by: -10).map { ago in
            let value = ago == 40 ? 27.9 : 24.6 - Double(90 - ago) * 0.018 + [0.3, -0.2, 0.1, -0.3, 0.2][(ago / 10) % 5]
            return SeriesPoint(date: today.adding(days: -ago), value: NutritionMath.round(value, digits: 1))
        }
    }
}
#endif
