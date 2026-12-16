#if DEBUG
import Foundation
import NutriKit

/// The vitamins and minerals of the demo. The amounts are made up, near those of common tables, and some are unknown on purpose: every sign of the
/// screens has to be seen. The sums are counted as the server counts them. Nothing here is taken from similar foods: the server does that only for
/// its owner, and these screens are the pictures in the store. The vitamins of the lunches are what the assistant has sent with its estimate.
struct DemoNutrients: Sendable {
    let catalogue: NutrientCatalogue
    let norms: [String: NutrientNorm]
    private let language: AppLanguage
    /// By the food, then by the code: in 100 g or ml.
    private let values: [String: [String: Double]]

    init(_ language: AppLanguage) {
        self.language = language
        var items: [NutrientCatalogue.Item] = [], norms: [String: NutrientNorm] = [:], values: [String: [String: Double]] = [:]
        for line in Self.table {
            let cells = line.components(separatedBy: ";").map { $0.trimmingCharacters(in: .whitespaces) }
            guard cells.count == 10 else { continue }
            let code = cells[0], limits = cells[6...8].map { Double($0) }
            items.append(.init(code: code, name: .init(en: cells[3], ru: cells[4], lt: cells[5]), unit: .init(rawValue: cells[1]), group: .init(rawValue: cells[2])))
            if limits.contains(where: { $0 != nil }) { norms[code] = NutrientNorm(value: limits[0], upperLimit: limits[1], riskLimit: limits[2]) }
            for (food, amount) in zip(Self.foods, cells[9].split(separator: " ")) { if let v = Double(amount) { values[food, default: [:]][code] = v } }
        }
        func group(_ group: NutrientCatalogue.Group, _ en: String, _ ru: String, _ lt: String) -> NutrientCatalogue.GroupName {
            .init(group: group, name: .init(en: en, ru: ru, lt: lt))
        }
        catalogue = NutrientCatalogue(groups: [
            group(.general, "General", "Общее", "Bendra"), group(.carbs, "Carbohydrates", "Углеводы", "Angliavandeniai"), group(.fats, "Fats", "Жиры", "Riebalai"),
            group(.protein, "Protein and amino acids", "Белки и аминокислоты", "Baltymai ir aminorūgštys"),
            group(.vitamins, "Vitamins", "Витамины", "Vitaminai"), group(.minerals, "Minerals", "Минералы", "Mineralai"),
        ], nutrients: items)
        self.norms = norms
        self.values = values
    }

    // MARK: What the server adds

    func complete(_ day: DiaryDay) -> DiaryDay {
        var day = day
        for i in day.entries.indices { complete(&day.entries[i]) }
        day.nutrients = Dictionary(uniqueKeysWithValues: catalogue.nutrients.map { ($0.code, sum($0.code, day.entries)) })
        day.norms = norms
        return day
    }
    private func complete(_ entry: inout DiaryEntry) {
        let n = entry.nutrients, key = key(of: entry)
        // What the diary has a column for.
        let columns = [("protein_g", n.protein), ("sugars_g", n.sugars), ("sat_fat_g", n.saturatedFat), ("fiber_g", n.fiber), ("salt_g", n.salt)]
        if entry.isDish {
            completeDish(&entry)
            for (code, value) in columns { entry.micros?[code] = value }
            return
        }
        var micros = (values[key] ?? [:]).mapValues { $0 * (entry.grams ?? 100) / 100 }
        for (code, value) in columns { micros[code] = value }
        entry.dataSource = entry.isEstimated ? .aiEstimate : nil
        // An entry logged again from "What fills the gaps" brings its own.
        entry.micros = values[key] == nil ? entry.micros : micros
    }
    /// A dish as the server gives it with `?nutrients=1`: the vitamins of each part, what every part knows for the whole, and what only some
    /// parts know as "at least", with the share of the calories that know it. The sauce of the lunch has what the assistant estimated.
    private func completeDish(_ entry: inout DiaryEntry) {
        for i in entry.components.indices {
            let p = entry.components[i]
            let key = p.foodID.map { String($0.dropFirst("food-".count)) } ?? (entry.id == "t5" ? "sauce" : "")
            // A part logged again from "What fills the gaps" brings its own.
            if let per100 = values[key] { entry.components[i].micros = per100.mapValues { $0 * p.grams / 100 } }
        }
        let parts = entry.components, kcal = parts.reduce(0) { $0 + ($1.nutrients.kcal ?? 0) }
        var whole: [String: Double] = [:], partial: [String: PartialAmount] = [:]
        for code in catalogue.nutrients.map(\.code) {
            let knowers = parts.filter { $0.micros?[code] != nil }, value = knowers.reduce(0) { $0 + ($1.micros?[code] ?? 0) }
            if knowers.isEmpty { continue }
            if knowers.count == parts.count { whole[code] = value } else {
                partial[code] = PartialAmount(value: value, coverage: kcal > 0 ? knowers.reduce(0) { $0 + ($1.nutrients.kcal ?? 0) } / kcal : 0)
            }
        }
        entry.micros = whole
        entry.microsPartial = partial
        entry.dataSource = .dish
    }
    /// The food of the demo, or the kind of lunch the AI has written down.
    private func key(of entry: DiaryEntry) -> String {
        if let id = entry.foodID { return String(id.dropFirst("food-".count)) }
        return entry.id == "t4" ? "borscht" : entry.id.hasPrefix("p") ? "curry" : ""
    }
    private func sum(_ code: String, _ entries: [DiaryEntry]) -> NutrientSum {
        // What the diary has a column for is known also from a food without vitamins.
        func amount(_ e: DiaryEntry) -> Double? { e.micros?[code] ?? Nutrient(rawValue: code).flatMap { e.nutrients[$0] } }
        // A dish that knows it only for some parts adds what they have, and the sum is "at least".
        func partly(_ e: DiaryEntry) -> Double { amount(e) == nil ? e.microsPartial?[code]?.value ?? 0 : 0 }
        let known = entries.filter { amount($0) != nil }, extra = entries.reduce(0) { $0 + partly($1) }
        let value = known.reduce(0) { $0 + (amount($1) ?? 0) } + extra
        func kcal(_ e: [DiaryEntry]) -> Double { e.reduce(0) { $0 + ($1.nutrients.kcal ?? 0) } }
        func part(_ isIn: (DiaryEntry) -> Bool) -> Double { known.filter(isIn).reduce(0) { $0 + (amount($1) ?? 0) } }
        /// Of a dish only its estimated parts are an estimate.
        func estimated(_ e: DiaryEntry) -> Double {
            guard e.isDish else { return e.isEstimated && e.similar.isEmpty ? amount(e) ?? 0 : 0 }
            return e.components.filter(\.isEstimated).reduce(0) { $0 + ($1.micros?[code] ?? 0) }
        }
        // As the server (dayTotals in micros.ts): such a dish weighs by the share of its energy that knows it.
        let partWeight = entries.reduce(0) { $0 + (amount($1) == nil ? ($1.nutrients.kcal ?? 0) * ($1.microsPartial?[code]?.coverage ?? 0) : 0) }
        let all = kcal(entries), isKnown = !known.isEmpty || extra > 0
        return NutrientSum(value: isKnown ? value : nil, coverage: all > 0 ? min(1, (kcal(known) + partWeight) / all) : 0, fromEstimates: entries.reduce(0) { $0 + estimated($1) },
                           fromSimilar: part { !$0.similar.isEmpty }, known: .entries(known.count, of: entries.count), percent: isKnown ? percent(code, value) : nil)
    }
    private func percent(_ code: String, _ value: Double) -> Double? { norms[code]?.value.map { (value / $0 * 100).rounded() } }

    /// The averages over the days that know the nutrient.
    func average(_ days: [DiaryDay]) -> [String: NutrientSum] {
        var all: [String: NutrientSum] = [:]
        for code in catalogue.nutrients.map(\.code) {
            let sums = days.compactMap { $0.nutrients?[code] }, known = sums.filter { $0.value != nil }
            func mean(_ of: (NutrientSum) -> Double) -> Double { known.isEmpty ? 0 : known.reduce(0) { $0 + of($1) } / Double(known.count) }
            let value = mean { $0.value ?? 0 }
            all[code] = NutrientSum(value: known.isEmpty ? nil : value, coverage: mean { $0.coverage }, fromEstimates: mean { $0.fromEstimates }, fromSimilar: mean { $0.fromSimilar },
                                    known: .days(known.count, complete: known.filter { !$0.isLowerBound }.count, of: days.count),
                                    percent: known.isEmpty ? nil : percent(code, value))
        }
        return all
    }

    // MARK: The card of a food and of a recipe

    /// In 100 g or ml, as the card of a food has them. nil: an own food, the tables do not have it.
    func micros(of food: Food) -> [String: Double]? { food.isMine ? nil : values[String(food.id.dropFirst("food-".count))] }
    /// The score of the card. Whole fruit has natural sugar, as the server reads it from the group of the database.
    func score(of food: Food) -> FoodScore {
        Self.score(food.per100, micros: micros(of: food), norms: norms, naturalSugar: food.id == "food-banana" || food.id == "food-apple")
    }
    /// A single recipe as the server sends it: the vitamins in 100 g of the dish and the score. What only some ingredients know is "at least",
    /// with the share of the calories that know it.
    func complete(_ recipe: Recipe) -> Recipe {
        var r = recipe
        let items = recipe.items ?? [], yield = recipe.yieldGrams
        guard !items.isEmpty, yield > 0 else { return r }
        func known(_ item: Recipe.Item) -> [String: Double]? { item.foodID.flatMap { values[String($0.dropFirst("food-".count))] } }
        let kcal = items.reduce(0) { $0 + ($1.nutrients.kcal ?? 0) }
        var all: [String: Double] = [:], partial: [String: PartialAmount] = [:]
        for code in catalogue.nutrients.map(\.code) {
            let knowers = items.filter { known($0)?[code] != nil }
            guard !knowers.isEmpty else { continue }
            let value = knowers.reduce(0) { $0 + (known($1)?[code] ?? 0) * $1.grams / 100 } / yield * 100
            if knowers.count == items.count { all[code] = value } else {
                partial[code] = PartialAmount(value: value, coverage: kcal > 0 ? knowers.reduce(0) { $0 + ($1.nutrients.kcal ?? 0) } / kcal : 0)
            }
        }
        r.micros = all.isEmpty ? nil : all
        r.microsPartial = partial
        r.score = Self.score(recipe.per100, micros: all, norms: norms, naturalSugar: false)
        return r
    }

    /// The score as the server counts it, without what it reads from the names and groups of the databases.
    static func score(_ p: Nutrients, micros: [String: Double]?, norms: [String: NutrientNorm], naturalSugar: Bool) -> FoodScore {
        typealias Part = FoodScore.Part
        if let kcal = p.kcal, kcal < 10 { return FoodScore(value: nil, reason: .littleEnergy) }
        func per(_ v: Double?) -> Double? { guard let v, let kcal = p.kcal, kcal > 0 else { return nil }; return v * 100 / kcal }
        func ramp(_ v: Double, _ from: Double, _ to: Double) -> Double { min(1, max(0, (v - from) / (to - from))) }
        func part(_ key: Part.Key, _ share: Double, _ reason: String, _ values: Part.Values) -> Part {
            Part(key: key, points: (25 * share).rounded(), reason: reason, values: values)
        }
        func round2(_ v: Double?) -> Double? { v.map { ($0 * 100).rounded() / 100 } }

        let protein = per(p.protein), fiber = per(p.fiber), a = (protein ?? 0) / 5, b = (fiber ?? 0) / 3
        let pfMissing = [protein == nil ? "protein_g" : nil, fiber == nil ? "fiber_g" : nil].compactMap { $0 }
        let pfValues = Part.Values(protein: round2(protein), fiber: round2(fiber), missing: pfMissing)
        let pf = !pfMissing.isEmpty && max(a, b) < 1 ? Part(key: .proteinFiber, points: nil, reason: "unknown", values: pfValues)
            : part(.proteinFiber, min(1, max(a, b)), min(1, max(a, b)) < 0.3 ? "little" : a >= b ? "protein" : "fiber", pfValues)

        let counted = ["vitamin_a_rae_ug", "vitamin_b1_mg", "vitamin_b2_mg", "niacin_ne_mg", "vitamin_b6_mg", "folate_dfe_ug", "vitamin_b12_ug", "vitamin_c_mg",
                       "vitamin_d_ug", "vitamin_e_mg", "vitamin_k1_ug", "calcium_mg", "iron_mg", "magnesium_mg", "phosphorus_mg", "potassium_mg", "zinc_mg",
                       "copper_mg", "manganese_mg", "selenium_ug"]
        let known = counted.compactMap { code -> (String, Double)? in
            guard let v = per(micros?[code]), let need = norms[code]?.value, need > 0 else { return nil }
            return (code, v * 100 / need)
        }
        let micro: Part
        if known.count < 15 {
            micro = Part(key: .micronutrients, points: nil, reason: "unknown",
                         values: Part.Values(known: known.count, total: counted.count, missing: counted.filter { c in !known.contains { $0.0 == c } }))
        } else {
            let share = min(1, known.reduce(0) { $0 + min(1, $1.1 / 15) } / Double(known.count) / 0.5)
            let top = known.filter { $0.1 >= 5 }.sorted { $0.1 > $1.1 }.prefix(3).map { Part.Top(code: $0.0, percent: $0.1.rounded()) }
            micro = part(.micronutrients, share, share < 0.3 ? "little" : "rich_in", Part.Values(known: known.count, total: counted.count, top: Array(top)))
        }

        let sugarG: Double? = naturalSugar ? 0 : p.sugars
        let most = (sugar: per(sugarG ?? p.carbs), sat: per(p.saturatedFat ?? p.fat))
        let percent = (sugar: most.sugar.map { $0 * 4 }, sat: most.sat.map { $0 * 9 })
        var lose = (sugar: percent.sugar.map { ramp($0, 10, 50) * ramp(sugarG ?? p.carbs ?? 0, 2.5, 5) }, sat: percent.sat.map { ramp($0, 10, 40) })
        if sugarG == nil, lose.sugar != 0 { lose.sugar = nil }
        if p.saturatedFat == nil, lose.sat != 0 { lose.sat = nil }
        let ssValues = Part.Values(sugarPercent: sugarG == nil ? nil : percent.sugar.map { min(100, $0.rounded()) },
                                   satFatPercent: p.saturatedFat == nil ? nil : percent.sat.map { min(100, $0.rounded()) }, sugarKind: naturalSugar ? "natural" : "total",
                                   missing: [lose.sugar == nil ? "sugars_g" : nil, lose.sat == nil ? "sat_fat_g" : nil].compactMap { $0 })
        let lost = (lose.sugar ?? 0) + (lose.sat ?? 0)
        let ss: Part
        if !ssValues.missing.isEmpty, lost < 1 { ss = Part(key: .sugarSatFat, points: nil, reason: "unknown", values: ssValues) } else {
            let bySugar = (lose.sugar ?? 0) >= 0.02, bySat = (lose.sat ?? 0) >= 0.02
            ss = part(.sugarSatFat, 1 - min(1, lost), bySugar && bySat ? "sugar_and_sat_fat" : bySugar ? "sugar" : bySat ? "sat_fat"
                      : naturalSugar && (per(p.sugars) ?? 0) * 4 > 10 ? "natural_sugar" : "low", ssValues)
        }

        let salt: Part
        if let g = p.salt ?? micros?["sodium_mg"].map({ $0 / 400 }), let dense = per(g) {
            let share = 1 - max(ramp(dense, 0.25, 1.25) * ramp(g, 0.3, 0.6), ramp(g, 0.3, 3))
            salt = part(.salt, share, share >= 0.98 ? "low" : share >= 0.5 ? "some" : "much", Part.Values(saltPer100kcal: round2(dense)))
        } else {
            salt = Part(key: .salt, points: nil, reason: "unknown", values: Part.Values(missing: ["salt_g"]))
        }
        let parts = [pf, micro, ss, salt], points = parts.compactMap(\.points)
        return FoodScore(value: points.count == parts.count ? points.reduce(0, +) : nil, reason: points.count == parts.count ? nil : .incomplete, parts: parts)
    }

    // MARK: The table

    private static let foods = ["porridge", "egg", "coffee", "buckwheat", "rye", "salmon", "banana", "apple", "borscht", "curry", "sauce"]
    /// Code; unit; group; names in en, ru, lt; norm; upper limit; limit of risk; amounts in the order of `foods`, "-" is unknown.
    private static let table = [
        "water_g; g; general; Water; Вода; Vanduo; ; ; ; 80 75 97 76 37 62 75 86 88 68 68",
        "caffeine_mg; mg; general; Caffeine; Кофеин; Kofeinas; ; ; ; 0 0 35 0 0 0 0 0 0 0 0",
        "fiber_g; g; carbs; Fibre; Клетчатка; Skaidulinės medžiagos; 25; ; ; -",
        "starch_g; g; carbs; Starch; Крахмал; Krakmolas; ; ; ; 11 0 0 17 36 0 5.4 0.05 2 12 1",
        "sugars_g; g; carbs; Sugars; Сахара; Cukrūs; ; ; ; -",
        "sat_fat_g; g; fats; Saturated fat; Насыщенные жиры; Sočiosios riebalų rūgštys; ; ; ; -",
        "mono_fat_g; g; fats; Monounsaturated fat; Мононенасыщенные жиры; Mononesočiosios riebalų rūgštys; ; ; ; 0.9 4.1 0.25 0.2 0.3 4.2 0.03 0.01 1 2 0",
        "omega3_g; g; fats; Omega-3; Омега-3; Omega-3; ; ; ; 0.03 0.08 0.01 0.03 0.03 2.3 0.03 0.01 0.05 0.1 0",
        "cholesterol_mg; mg; fats; Cholesterol; Холестерин; Cholesterolis; ; ; ; 5 373 3 0 0 63 0 0 4 30 0",
        "protein_g; g; protein; Protein; Белки; Baltymai; 46; ; ; -",
        "leucine_g; g; protein; Leucine; Лейцин; Leucinas; 2.7; ; ; 0.35 1.09 0.1 0.26 0.58 1.8 0.07 0.01 0.13 0.7 0.4",
        "vitamin_a_rae_ug; ug; vitamins; Vitamin A (RAE); Витамин A (RAE); Vitaminas A (RAE); 700; ; ; 35 149 12 0 0 50 3 3 90 20 0",
        "lycopene_ug; ug; vitamins; Lycopene; Ликопин; Likopenas; ; ; ; 0 0 0 0 0 0 0 0 320 150 0",
        "vitamin_b1_mg; mg; vitamins; Vitamin B1 (thiamin); Витамин B1 (тиамин); Vitaminas B1 (tiaminas); 1.1; ; ; 0.1 0.066 0.01 0.04 0.43 0.34 0.031 0.017 0.03 0.06 0.06",
        "vitamin_b2_mg; mg; vitamins; Vitamin B2 (riboflavin); Витамин B2 (рибофлавин); Vitaminas B2 (riboflavinas); 1.1; ; ; 0.12 0.513 0.1 0.04 0.34 0.15 0.073 0.026 0.03 0.08 0.07",
        "niacin_ne_mg; mg; vitamins; Niacin equivalents (NE); Ниациновый эквивалент (NE); Niacino ekvivalentas (NE); 14; ; ; 1 3.1 0.5 1.6 5.2 10 0.9 0.1 0.7 4.5 1.3",
        "vitamin_b5_mg; mg; vitamins; Vitamin B5 (pantothenic acid); Витамин B5 (пантотеновая кислота); Vitaminas B5 (pantoteno rūgštis); 5; ; ; 0.45 1.4 0.25 0.36 0.44 1.5 0.33 0.06 0.12 0.6 0.17",
        "vitamin_b6_mg; mg; vitamins; Vitamin B6; Витамин B6; Vitaminas B6; 1.3; 100; ; 0.04 0.12 0.03 0.08 0.075 0.65 0.37 0.04 0.05 0.2 0.1",
        "biotin_ug; ug; vitamins; Biotin (vitamin B7); Биотин (витамин B7); Biotinas (vitaminas B7); 30; ; ; 2 19.4 0.5 - - 5 0.2 0.1 - - -",
        "folate_dfe_ug; ug; vitamins; Folate (DFE); Фолаты (DFE); Folatai (DFE); 400; ; ; 12 44 3 14 110 29 20 3 10 8 20",
        "vitamin_b12_ug; ug; vitamins; Vitamin B12; Витамин B12; Vitaminas B12; 2.4; ; ; 0.25 1.11 0.15 0 0 2.8 0 0 0.15 0.15 0",
        "vitamin_c_mg; mg; vitamins; Vitamin C; Витамин C; Vitaminas C; 75; 2000; ; 0 0 0.2 0 0.4 3.7 8.7 4.6 6 2 0",
        "vitamin_d_ug; ug; vitamins; Vitamin D; Витамин D; Vitaminas D; 15; 100; ; 0.4 2.2 0.25 0 0 13 0 0 0.02 0.1 0",
        "vitamin_e_mg; mg; vitamins; Vitamin E (alpha-tocopherol); Витамин E (альфа-токоферол); Vitaminas E (alfa tokoferolis); 15; ; ; 0.1 1.03 0.03 0.09 0.33 1.1 0.1 0.18 0.2 0.5 0",
        "vitamin_k1_ug; ug; vitamins; Vitamin K1 (phylloquinone); Витамин K1 (филлохинон); Vitaminas K1 (filochinonas); 90; ; ; 0.3 0.3 0.1 1.9 1.2 0.1 0.5 2.2 8 3 0",
        "choline_mg; mg; vitamins; Choline; Холин; Cholinas; 425; 3500; ; 12 294 4 20 14.6 91 9.8 3.4 8 30 16",
        "calcium_mg; mg; minerals; Calcium; Кальций; Kalcis; 1000; 2500; ; 75 50 45 7 73 15 5 6 20 22 25",
        "iron_mg; mg; minerals; Iron; Железо; Geležis; 18; 45; ; 0.7 1.19 0.05 0.8 2.83 0.34 0.26 0.12 0.5 0.8 1.7",
        "magnesium_mg; mg; minerals; Magnesium; Магний; Magnis; 320; ; ; 28 10 7 51 40 30 27 5 12 18 61",
        "phosphorus_mg; mg; minerals; Phosphorus; Фосфор; Fosforas; 700; 4000; ; 110 172 40 70 125 252 22 11 35 90 155",
        "potassium_mg; mg; minerals; Potassium; Калий; Kalis; 2600; ; ; 120 126 90 88 166 384 358 107 170 180 225",
        "sodium_mg; mg; minerals; Sodium; Натрий; Natris; 1500; ; 2300; 40 124 16 4 603 61 1 1 300 280 3833",
        "zinc_mg; mg; minerals; Zinc; Цинк; Cinkas; 8; 40; ; 0.6 1.05 0.15 0.61 1.14 0.43 0.15 0.04 0.25 0.8 0.07",
        "copper_mg; mg; minerals; Copper; Медь; Varis; 0.9; 10; ; 0.07 0.013 0.01 0.146 0.186 0.05 0.078 0.027 0.05 0.07 0.06",
        "manganese_mg; mg; minerals; Manganese; Марганец; Manganas; 1.8; 11; ; 0.6 0.026 0.03 0.4 0.824 0.02 0.27 0.035 0.15 0.3 0.38",
        "selenium_ug; ug; minerals; Selenium; Селен; Selenas; 55; 400; ; 6 30.8 0.9 2.2 30.9 41 1 0 1.5 9 1.1",
        "iodine_ug; ug; minerals; Iodine; Йод; Jodas; 150; 1100; ; 8 49 6 - - 12 - - - - -",
        "chromium_ug; ug; minerals; Chromium; Хром; Chromas; 25; ; ; -",
        "molybdenum_ug; ug; minerals; Molybdenum; Молибден; Molibdenas; 45; 2000; ; - 17 - - - - - - - - -",
        "fluoride_ug; ug; minerals; Fluoride; Фториды; Fluoridai; 3000; 10000; ; - - 90 - - - - - - - -",
    ]
}
#endif
