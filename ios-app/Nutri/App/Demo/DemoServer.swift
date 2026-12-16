#if DEBUG
import Foundation
import NutriKit

/// The server of previews, UI tests and screenshots: answers from memory with the same JSON as the real one, so `NutriSession`, `DiaryStore`
/// and every screen run as they do in the app. Changes are kept until the app is closed.
actor DemoServer: HTTPTransport {
    private let data: DemoData
    private let minIOSVersion: String?
    private var me: Me
    private var goals: Goals?
    private var entries: [DiaryEntry]
    private var deleted: [String: DiaryEntry] = [:]
    private var foods: [Food]
    private var recipes: [Recipe]
    private var weights: [WeightPoint]
    private let bodyFat: [SeriesPoint]
    private var connections: [[String: Any]]
    private var isOffline = false
    private var refusesEntries = false
    private let isNewDay: Bool
    private let vitamins: DemoNutrients

    /// - Parameter isNewAccount: nothing is known about the person yet: no targets, no weight, an empty profile, nothing logged.
    init(_ data: DemoData, needsConsent: Bool = false, isNewDay: Bool = false, isNewAccount: Bool = false, hasMacroGoals: Bool = true,
         minIOSVersion: String? = nil) {
        self.data = data
        self.minIOSVersion = minIOSVersion
        vitamins = DemoNutrients(data.language)
        self.isNewDay = isNewDay || isNewAccount
        var me = data.me
        me.consentRequired = needsConsent
        if !needsConsent { Self.consent(&me, data.now.addingTimeInterval(-90 * 86_400)) }
        if isNewAccount {
            me.user.sex = nil
            me.user.birthYear = nil
            me.user.heightCm = nil
            me.user.activity = nil
            me.user.goalWeightKg = nil
        }
        self.me = me
        goals = isNewAccount ? nil : hasMacroGoals ? data.goals : Goals(kcal: data.goals.kcal, fiber: data.goals.fiber)
        entries = isNewAccount ? [] : isNewDay ? data.entries.filter { $0.date != data.today } : data.entries
        foods = data.foods
        recipes = data.recipes
        weights = isNewAccount ? [] : data.weights
        bodyFat = isNewAccount ? [] : data.bodyFat
        connections = isNewDay || isNewAccount ? [] : [data.connection]
    }

    func setOffline(_ offline: Bool) { isOffline = offline }
    /// From now on new entries are refused, as when the limit of the account is reached.
    func refuseEntries() { refusesEntries = true }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        if isOffline { throw URLError(.notConnectedToInternet) }
        let url = URLComponents(url: request.url, resolvingAgainstBaseURL: false)
        // Without "api" and "v1".
        let path = Array((url?.path ?? "").split(separator: "/").map(String.init).dropFirst(2))
        let query = Dictionary((url?.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { $1 }
        let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        if refusesEntries, request.method == "POST", path.first == "diary" {
            return HTTPResponse(status: 400, headers: [:], body: Data(#"{"error":"limit_reached","message":"The daily limit is reached"}"#.utf8))
        }
        guard let answer = try answer(request.method, path, query, body) else {
            return HTTPResponse(status: 404, headers: [:], body: Data(#"{"error":"not_found","message":"Not in the demo"}"#.utf8))
        }
        return HTTPResponse(status: 200, headers: ["content-type": "application/json"], body: answer)
    }

    private func answer(_ method: String, _ path: [String], _ query: [String: String], _ body: [String: Any]) throws -> Data? {
        switch path.first ?? "" {
        case "config":
            return try json(ServerConfig(version: "0.6.0", mcpURL: "https://example.com/mcp", google: true, apple: true, openSignup: true,
                                         minIOSVersion: minIOSVersion))
        case "auth": return text(#"{"token":"demo"}"#)
        case "me": return try account(method, path, body)
        case "goals": return path.last == "calculate" ? try suggestion(body) : try setGoals(body)
        case "diary": return try diary(method, path, query, body)
        case "foods": return try food(method, path, query, body)
        case "recipes": return try recipe(method, path, body)
        case "weights": return weight(method, path, body)
        case "progress": return path.count == 1 ? try progress() : try series(query)
        case "stats": return try stats(Int(query["days"] ?? "") ?? 7)
        case "nutrients": return try json(vitamins.catalogue)
        case "norms": return try json(["norms": vitamins.norms])
        case "gaps": return try gaps()
        case "photos": return method == "POST" ? text(#"{"photo_id":"demo-photo"}"#) : nil
        case "connections":
            if method == "DELETE" { connections.removeAll { $0["id"] as? String == path.last } }
            return try json(object: ["connections": connections])
        case "audit": return try json(object: ["actions": isNewDay ? [] : data.audit])
        default: return nil
        }
    }

    // MARK: Small things

    private var ok: Data { text(#"{"ok":true}"#) }
    private func text(_ json: String) -> Data { Data(json.utf8) }
    private func json<T: Encodable>(_ value: T) throws -> Data { try JSONEncoder().encode(value) }
    private func json(object: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: object) }
    private func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: try json(value)) as? [String: Any] ?? [:]
    }
    private func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }
    private func date(_ value: Any?) -> DiaryDate? { (value as? String).flatMap { DiaryDate($0) } }
    private func meal(_ value: Any?) -> Meal? { (value as? String).flatMap { Meal(rawValue: $0) } }

    // MARK: Account

    private func account(_ method: String, _ path: [String], _ body: [String: Any]) throws -> Data {
        if method == "GET", path.count == 1 { return try json(me) }
        switch path.last {
        case "consent": Self.consent(&me, data.now)
        case "revoke":
            me.consentRequired = true
            me.user.healthConsentAt = nil
            me.user.healthConsentRevokedAt = data.now
        case "apple": me.user.appleLinked = method == "POST"
        case "google": me.user.googleLinked = method == "POST"
        case "me" where method == "PATCH": change(&me.user, body)
        default: break
        }
        return try json(["user": me.user])
    }
    private static func consent(_ me: inout Me, _ moment: Date) {
        me.consentRequired = false
        me.user.termsAcceptedAt = moment
        me.user.healthConsentAt = moment
        me.user.healthConsentRevokedAt = nil
    }
    /// A key that is there changes its field, `null` empties it.
    private func change(_ user: inout UserProfile, _ body: [String: Any]) {
        if let code = body["locale"] as? String, let language = AppLanguage(rawValue: code) { user.language = language }
        if let zone = body["timezone"] as? String { user.timeZoneID = zone }
        if let value = body["sex"] { user.sex = (value as? String).flatMap { Sex(rawValue: $0) } }
        if let value = body["birth_year"] { user.birthYear = number(value).map { Int($0) } }
        if let value = body["height_cm"] { user.heightCm = number(value) }
        if let value = body["activity"] { user.activity = number(value) }
        if let value = body["goal_weight_kg"] { user.goalWeightKg = number(value) }
    }
    /// The same sums as `calcGoals` of the server.
    private func suggestion(_ body: [String: Any]) throws -> Data? {
        guard let kg = number(body["weight_kg"]), let height = number(body["height_cm"]), let born = number(body["birth_year"]) else { return nil }
        let rate = number(body["rate_pct"]) ?? 0, age = Double(data.today.year) - born
        let bmr = 10 * kg + 6.25 * height - 5 * age + (body["sex"] as? String == "m" ? 5 : -161), tdee = bmr * (number(body["activity"]) ?? 1.4)
        let raw = ((tdee + rate / 100 * kg * 1100) / 10).rounded() * 10
        let kcal = max(1200, raw), protein = min((kg * 1.6).rounded(), (kcal * 0.35 / 4).rounded()), fat = (kcal * 0.3 / 9).rounded()
        let goals = Goals(kcal: kcal, protein: protein, fat: fat, carbs: max(0, ((kcal - protein * 4 - fat * 9) / 4).rounded()), fiber: 30)
        let warnings = raw < 1200 ? ["The calculated target was below 1200 kcal and was raised to 1200."] : []
        return try json(object: ["bmr": bmr.rounded(), "tdee": tdee.rounded(), "goals": try object(goals), "warnings": warnings])
    }
    private func setGoals(_ body: [String: Any]) throws -> Data {
        goals = Goals(kcal: number(body["kcal"]), protein: number(body["protein_g"]), fat: number(body["fat_g"]), carbs: number(body["carbs_g"]),
                      fiber: number(body["fiber_g"]))
        return try json(["goals": goals])
    }
    private func weight(_ method: String, _ path: [String], _ body: [String: Any]) -> Data {
        if method == "DELETE" { weights.removeAll { $0.date.description == path.last } }
        if let kg = number(body["kg"]), let day = date(body["date"]) {
            weights.removeAll { $0.date == day }
            weights.append(WeightPoint(date: day, kg: kg, trend: weights.last?.trend ?? kg))
            weights.sort { $0.date < $1.date }
        }
        return ok
    }

    // MARK: Diary

    private func day(_ date: DiaryDate) -> DiaryDay {
        DiaryDay(date: date, today: data.today, localTime: "19:04", timeZoneID: data.timeZone.identifier, entries: entries.filter { $0.date == date }, goals: goals)
    }
    private func diary(_ method: String, _ path: [String], _ query: [String: String], _ body: [String: Any]) throws -> Data? {
        // As on the server, the answer to a change has no vitamins: the day is read again for them.
        if method == "GET" { return try json(vitamins.complete(day(date(query["date"]) ?? data.today))) }
        if path.last == "copy" { return try copy(body) }
        guard path.count > 2 else {
            // An id that is known already is a repeat: the first answer got lost, or the button was pressed twice.
            let known = Set(entries.map(\.id) + deleted.keys), sent = added(body)
            entries += sent.filter { !known.contains($0.id) }
            return try sent.first.map { try json(["day": day($0.date)]) }
        }
        let id = path[2]
        if path.last == "restore" {
            guard let back = deleted.removeValue(forKey: id) else { return nil }
            entries.append(back)
            return try json(["day": day(back.date)])
        }
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return nil }
        if method == "DELETE" {
            let gone = entries.remove(at: i)
            deleted[id] = gone
            return try json(["day": day(gone.date)])
        }
        entries[i] = change(body).applied(to: entries[i])
        return try json(["day": day(entries[i].date)])
    }
    private func added(_ body: [String: Any]) -> [DiaryEntry] {
        let day = date(body["date"]) ?? data.today, meal = meal(body["meal"]) ?? .snack
        return (body["items"] as? [[String: Any]] ?? []).map { added($0, day, meal) }
    }
    private func added(_ item: [String: Any], _ day: DiaryDate, _ meal: Meal) -> DiaryEntry {
        let id = item["id"] as? String ?? UUID().uuidString, grams = number(item["grams"])
        if let food = foods.first(where: { $0.id == item["food_id"] as? String }) {
            let amount = grams ?? 100
            return DiaryEntry(id: id, date: day, meal: meal, name: food.name, amount: amount, unit: food.basis.rawValue, grams: amount, foodID: food.id,
                              nutrients: NutritionMath.scale(food.per100, quantity: amount), source: .search, createdAt: Date())
        }
        if let recipe = recipes.first(where: { $0.id == item["recipe_id"] as? String }) {
            let servings = number(item["servings"]), weight = grams ?? (servings ?? 1) * recipe.servingGrams
            return DiaryEntry(id: id, date: day, meal: meal, name: recipe.name, amount: servings ?? weight, unit: servings == nil ? "g" : "serving",
                              grams: weight, recipeID: recipe.id, nutrients: NutritionMath.scale(recipe.per100, quantity: weight), source: .recipe,
                              createdAt: Date())
        }
        if let parts = item["components"] as? [[String: Any]] { return dish(id, item, parts, grams, day, meal) }
        let micros = (item["micros"] as? [String: Any])?.compactMapValues { number($0) }
        return DiaryEntry(id: id, date: day, meal: meal, name: item["name"] as? String ?? "", amount: grams ?? 1, unit: grams == nil ? "serving" : "g",
                          grams: grams, nutrients: values(item), source: .manual, isEstimated: item["estimated"] as? Bool ?? false, createdAt: Date(),
                          micros: micros)
    }
    private func values(_ item: [String: Any]) -> Nutrients {
        Nutrients(kcal: number(item["kcal"]), protein: number(item["protein_g"]), fat: number(item["fat_g"]), saturatedFat: number(item["sat_fat_g"]),
                  carbs: number(item["carbs_g"]), sugars: number(item["sugars_g"]), fiber: number(item["fiber_g"]), salt: number(item["salt_g"]))
    }
    /// A dish: its parts as they are now, foods by their id, the rest with the numbers sent; the row is their sum. A macro that one part does not
    /// know is unknown for the dish.
    private func dish(_ id: String, _ item: [String: Any], _ given: [[String: Any]], _ grams: Double?, _ day: DiaryDate, _ meal: Meal) -> DiaryEntry {
        let parts = given.map { p -> DishPart in
            let g = number(p["grams"]) ?? 0
            if let food = foods.first(where: { $0.id == p["food_id"] as? String }) {
                return DishPart(foodID: food.id, name: food.name, grams: g, nutrients: NutritionMath.scale(food.per100, quantity: g), isEstimated: food.isEstimated)
            }
            return DishPart(name: p["name"] as? String ?? "", grams: g, nutrients: values(p), isEstimated: p["estimated"] as? Bool ?? true,
                            micros: (p["micros"] as? [String: Any])?.compactMapValues { number($0) })
        }
        let sum = NutritionMath.sum(parts.map(\.nutrients)), weight = grams ?? parts.reduce(0) { $0 + $1.grams }
        var total = sum.totals
        for n in sum.incomplete { total[n] = nil }
        return DiaryEntry(id: id, date: day, meal: meal, name: item["name"] as? String ?? "", amount: weight, unit: "g", grams: weight, nutrients: total,
                          source: .manual, isEstimated: parts.contains(where: \.isEstimated), createdAt: Date(), dataSource: .dish, components: parts)
    }
    /// As the server: today with its vitamins, the lunches, dinners and snacks of four weeks with theirs, the recipes of which a portion fits.
    private func gaps() throws -> Data {
        let t = data.today, today = vitamins.complete(day(t))
        let past = try (1...27).compactMap { ago -> [String: Any]? in
            let d = vitamins.complete(day(t.adding(days: -ago))), meals = d.entries.filter { $0.meal != .breakfast }
            return meals.isEmpty ? nil : ["date": d.date.description, "entries": try meals.map { try object($0) }]
        }
        let room = (goals?.kcal).map { $0 - (today.totals.kcal ?? 0) } ?? 0
        let fits = recipes.filter { ($0.perServing.kcal ?? .infinity) <= room }.prefix(12).map { vitamins.complete($0) }
        return try json(object: ["day": try object(today), "past": past, "recipes": try fits.map { try object($0) }])
    }
    private func change(_ body: [String: Any]) -> EntryChange {
        func value(_ key: String) -> FieldChange<Double> { body[key] == nil ? .keep : number(body[key]).map { .set($0) } ?? .clear }
        func words(_ key: String) -> FieldChange<String> { body[key] == nil ? .keep : (body[key] as? String).map { .set($0) } ?? .clear }
        return EntryChange(grams: number(body["grams"]), meal: meal(body["meal"]), date: date(body["date"]), name: body["name"] as? String,
                           kcal: number(body["kcal"]), protein: value("protein_g"), fat: value("fat_g"), carbs: value("carbs_g"), note: words("note"),
                           photoID: words("photo_id"))
    }
    private func copy(_ body: [String: Any]) throws -> Data? {
        guard let from = date(body["from_date"]), let to = date(body["to_date"]) else { return nil }
        let only = meal(body["meal"]), toMeal = meal(body["to_meal"])
        let found = entries.filter { $0.date == from && (only == nil || $0.meal == only) }
        guard !found.isEmpty else { return nil }
        for old in found {
            var new = old
            new.id = UUID().uuidString
            new.date = to
            new.meal = toMeal ?? old.meal
            new.source = .copy
            new.loggedBy = nil
            entries.append(new)
        }
        return try json(["day": day(to)])
    }

    // MARK: Foods and recipes

    private func food(_ method: String, _ path: [String], _ query: [String: String], _ body: [String: Any]) throws -> Data? {
        let place = path.count > 1 ? path[1] : ""
        if method == "GET" {
            switch place {
            case "recent": return try json(["foods": foods.filter { $0.lastGrams != nil }])
            case "search":
                let words = (query["q"] ?? "").lowercased()
                let own = foods.filter { $0.name.lowercased().contains(words) }
                // Products of the shops come after the own foods and stay in the database, as on the real server.
                let shops = query["off"] == "1" ? data.shopFoods.filter { f in f.name.lowercased().contains(words) && !own.contains { $0.id == f.id } } : []
                foods += shops.filter { f in !foods.contains { $0.id == f.id } }
                return try json(["foods": own + shops])
            case "barcode":
                if path.last == DemoData.cardCode, let salmon = foods.first(where: { $0.id == "food-salmon" }) { return try json(["food": salmon]) }
                guard let found = foods.first(where: { $0.barcode != nil && $0.barcode == path.last }) else { return text(#"{"food":null}"#) }
                return try json(["food": found])
            default: return try foods.first { $0.id == place }.map { try json(object: ["food": card($0)]) }
            }
        }
        // "Not similar": the demo takes nothing from similar foods (DemoNutrients), so there is nothing to take away.
        if method == "DELETE", path.count == 3, path[2] == "similar" { return foods.contains { $0.id == place && $0.isMine } ? ok : nil }
        if method == "DELETE" {
            foods.removeAll { $0.id == place }
            return ok
        }
        let values = body["per100"] as? [String: Any] ?? body
        let per100 = Nutrients(kcal: number(values["kcal"]), protein: number(values["protein_g"]), fat: number(values["fat_g"]), carbs: number(values["carbs_g"]))
        let saved = Food(id: method == "PATCH" ? place : body["id"] as? String ?? UUID().uuidString, name: body["name"] as? String ?? "",
                         barcode: body["barcode"] as? String, per100: per100)
        foods.removeAll { $0.id == saved.id }
        foods.insert(saved, at: 0)
        return try json(["food": saved])
    }

    /// The card of a food: the food of the lists with the whole composition, the score and where the numbers come from. Without the number of
    /// the food in its database: the demo foods are not those of the databases.
    private func card(_ food: Food) throws -> [String: Any] {
        var card = try object(food)
        card["micros"] = vitamins.micros(of: food) ?? NSNull()
        card["score"] = try object(vitamins.score(of: food))
        card["carbs_with_fiber"] = false
        card["source_id"] = NSNull()
        if food.isMine {
            card["data_source"] = NSNull()
            card["source_info"] = NSNull()
        } else if food.barcode != nil {
            card["data_source"] = "off"
            card["source_info"] = ["name": "Open Food Facts", "short": "Open Food Facts (ODbL)", "version": NSNull(), "licence": "ODbL 1.0",
                                   "licence_url": "https://opendatacommons.org/licenses/odbl/1-0/", "url": "https://openfoodfacts.org",
                                   "attribution": "Contains data from Open Food Facts, openfoodfacts.org, under the Open Database Licence (ODbL)",
                                   "changes": "Values per 100 g or 100 ml, converted from grams to mg and µg."]
        } else {
            card["data_source"] = "usda_foundation"
            card["source_info"] = ["name": "USDA FoodData Central, Foundation Foods", "short": "USDA FoodData Central (CC0)", "version": "2026-10-29",
                                   "licence": "CC0 1.0 (public domain)", "licence_url": "https://creativecommons.org/publicdomain/zero/1.0/",
                                   "url": "https://fdc.nal.usda.gov",
                                   "attribution": "U.S. Department of Agriculture, Agricultural Research Service. FoodData Central. fdc.nal.usda.gov",
                                   "changes": Self.usdaChanges]
        }
        return card
    }

    /// As the server has it (`GET /sources`).
    private static let usdaChanges = "Carbohydrate is shown without fibre, and where the fibre is unknown it is left out or marked \"with fibre\". Salt is calculated "
        + "from sodium, vitamin D in IU is converted to µg; omega-3, omega-6 and niacin equivalents are summed from their parts. Fatty acid 18:3 published without "
        + "a closer name is read as alpha-linolenic acid (ALA), which it nearly all is in ordinary food; not in spirulina and black currants, where much of it is "
        + "gamma-linolenic acid. Values that contradict each other (amino acids above the protein, fatty acids above the fat) or that are in a wrong unit are left out."

    private func recipe(_ method: String, _ path: [String], _ body: [String: Any]) throws -> Data? {
        if path.count == 1, method == "POST" {
            let id = body["id"] as? String ?? UUID().uuidString
            // A repeat of the same id: the first answer got lost.
            if let known = recipes.first(where: { $0.id == id }) { return try json(["recipe": known]) }
            guard let new = made(id, body) else { return nil }
            recipes.insert(new, at: 0)
            return try json(["recipe": new])
        }
        if path.count == 1 {
            // The list comes without the ingredients.
            let short = recipes.map { recipe in
                var r = recipe
                r.items = nil
                return r
            }
            return method == "GET" ? try json(["recipes": short]) : nil
        }
        guard let i = recipes.firstIndex(where: { $0.id == path[1] }) else { return nil }
        switch method {
        case "DELETE":
            recipes.remove(at: i)
            return ok
        case "PUT": recipes[i] = made(path[1], body, over: recipes[i]) ?? recipes[i]
        case "PATCH": recipes[i].photoID = body["photo_id"] as? String
        default: break
        }
        return try json(["recipe": vitamins.complete(recipes[i])])
    }
    /// The numbers come from the ingredients: those of the database by `foodID`, an estimate with its own.
    private func made(_ id: String, _ body: [String: Any], over old: Recipe? = nil) -> Recipe? {
        let items = (body["items"] as? [[String: Any]] ?? []).compactMap { item -> Recipe.Item? in
            guard let grams = number(item["grams"]) else { return nil }
            if let food = foods.first(where: { $0.id == item["food_id"] as? String }) {
                return Recipe.Item(foodID: food.id, name: food.name, grams: grams, nutrients: NutritionMath.scale(food.per100, quantity: grams))
            }
            let values = Nutrients(kcal: number(item["kcal"]), protein: number(item["protein_g"]), fat: number(item["fat_g"]), carbs: number(item["carbs_g"]),
                                   fiber: number(item["fiber_g"]))
            return Recipe.Item(foodID: nil, name: item["name"] as? String ?? "", grams: grams, nutrients: values)
        }
        let weight = number(body["yield_g"]) ?? items.reduce(0) { $0 + $1.grams }
        guard !items.isEmpty, weight > 0 else { return nil }
        let total = NutritionMath.sum(items.map(\.nutrients)).totals
        return Recipe(id: id, name: body["name"] as? String ?? "", servings: number(body["servings"]) ?? 1, yieldGrams: weight,
                      per100: total.mapKnown { _, v in v / weight * 100 }, instructions: body["instructions"] as? String,
                      photoID: body["photo_id"] == nil ? old?.photoID : body["photo_id"] as? String, items: items, loggedBy: old?.loggedBy,
                      createdAt: old?.createdAt ?? data.now)
    }

    // MARK: Progress

    private func progress() throws -> Data {
        let t = data.today
        func at(_ p: WeightPoint?) -> [String: Any]? { p.map { ["date": $0.date.description, "kg": $0.kg, "trend": $0.trend ?? $0.kg] } }
        var weight: [String: Any] = ["goal_kg": 64, "weekly_change_kg": -0.25]
        weight["latest"] = at(weights.last)
        weight["first"] = at(weights.first)
        // As the server: every part, null where it was never measured. The arm stays so.
        var body: [String: Any] = ["bodyfat_pct": NSNull(), "waist_cm": NSNull(), "chest_cm": NSNull(), "arm_cm": NSNull()]
        if let fat = bodyFat.last {
            body["bodyfat_pct"] = ["date": fat.date.description, "value": fat.value]
            body["waist_cm"] = ["date": t.adding(days: -9).description, "value": 78]
            body["chest_cm"] = ["date": t.adding(days: -9).description, "value": 91.5]
        }
        // The workouts an AI has written down this week; a new account has none.
        let exercise: [String: Any] = bodyFat.isEmpty ? ["week_kcal": 0, "week_minutes": 0, "week_sessions": 0]
            : ["week_kcal": 860, "week_minutes": 145, "week_sessions": 3]
        let totals: [String: Any] = ["first_date": t.adding(days: -90).description, "logged_days": 84, "entries": 512]
        let report: [String: Any] = ["today": t.description, "weight": weight, "body": body, "exercise": exercise, "totals": totals]
        return try JSONSerialization.data(withJSONObject: report)
    }
    private func series(_ query: [String: String]) throws -> Data? {
        let kind = MetricSeries.Kind(rawValue: query["kind"] ?? ""), first = data.today.adding(days: -(Int(query["days"] ?? "") ?? 3650))
        var points: [SeriesPoint] = []
        if kind == .weight { points = weights.map { SeriesPoint(date: $0.date, value: $0.kg, trend: $0.trend) } }
        if kind == .bodyFat { points = bodyFat }
        if kind == .kcal {
            for ago in (0..<15).reversed() {
                let d = day(data.today.adding(days: -ago))
                if !d.entries.isEmpty, let kcal = d.totals.kcal { points.append(SeriesPoint(date: d.date, value: kcal, isIncomplete: d.isIncomplete(.kcal))) }
            }
        }
        return try json(MetricSeries(kind: kind, points: points.filter { $0.date > first }))
    }
    private func stats(_ count: Int) throws -> Data {
        let t = data.today
        let days = (0..<max(1, count)).reversed().map { day(t.adding(days: -$0)) }.filter { !$0.entries.isEmpty }
        let rows = try days.map { d -> [String: Any] in
            var row = try object(d.totals)
            row["date"] = d.date.description
            row["entries"] = d.entries.count
            row["incomplete"] = d.incomplete.map(\.rawValue)
            return row
        }
        var target: Any = NSNull()
        if let goals { target = try object(goals) }
        func average(_ n: Nutrient) -> Double? {
            let known = days.filter { !$0.isIncomplete(n) }.compactMap { $0.totals[n] }
            return known.isEmpty ? nil : NutritionMath.round(known.reduce(0, +) / Double(known.count), digits: 1)
        }
        let averages = Nutrients(kcal: average(.kcal), protein: average(.protein), fat: average(.fat), carbs: average(.carbs))
        let report: [String: Any] = ["from": t.adding(days: 1 - count).description, "to": t.description, "today": t.description, "days": rows,
                                     "logged_days": days.count, "average": try object(averages), "goals": target,
                                     "nutrients": try object(vitamins.average(days.map(vitamins.complete))), "norms": try object(vitamins.norms)]
        return try JSONSerialization.data(withJSONObject: report)
    }
}
#endif
