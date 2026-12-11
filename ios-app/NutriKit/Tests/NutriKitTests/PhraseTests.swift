import Foundation
import Testing
@testable import NutriKit

/// "творога 200 gram = 200; яйца 2 piece ≈ 100 @breakfast; кофе 1 piece usual ≈ 200": what a draft holds, in one line.
private func summary(_ d: FoodLogDraft) -> String {
    let n = NumberText(.en)
    let items = d.items.map { i -> String in
        var s = i.name
        if let a = i.amount {
            s += " \(n(a.count, digits: 2)) \(a.unit.rawValue)".replacingOccurrences(of: ",", with: "")
            if let size = a.size { s += " \(size.rawValue)" }
            if a.isApproximate { s += " about" }
            if a.isAssumed { s += " usual" }
        }
        if let g = i.grams { s += (i.gramsOrigin == .stated ? " = " : " ≈ ") + n(g, digits: 1).replacingOccurrences(of: ",", with: "") } else { s += " ?" }
        if let k = i.estimate?.kcal { s += " \(n(k)) kcal" }
        if let m = i.meal { s += " @\(m.rawValue)" }
        return s
    }
    return (d.dayOffset.map { "[day \($0)] " } ?? "") + items.joined(separator: "; ")
}

private func food(_ name: String, _ kcal: Double?, id: String? = nil, mine: Bool = false, source: FoodSource = .usda, basis: FoodBasis = .g, portions: [FoodPortion] = []) -> Food {
    Food(id: id ?? name, name: name, source: mine ? .user : source, isMine: mine, basis: basis, per100: Nutrients(kcal: kcal), portions: portions)
}
/// The server's search: every word of the question is somewhere in the text of the food. Names and order as the real catalogue gives them.
private actor Catalogue {
    private(set) var asked: [String] = []
    /// Name, calories, and what the server searches besides the name.
    private let foods: [(Food, String)]
    private let isOffline: Bool
    init(_ foods: [(Food, String)], isOffline: Bool = false) { self.foods = foods; self.isOffline = isOffline }
    func search(_ q: String) throws -> [Food] {
        asked.append(q)
        if isOffline { throw URLError(.notConnectedToInternet) }
        let words = TextNormalizer.words(q)
        return foods.filter { f in let text = TextNormalizer.fold(f.0.name + " " + f.1); return words.allSatisfy(text.contains) }.map(\.0)
    }
}
private let russian = Catalogue([
    (food("Козье молоко", 69), "goat milk"), (food("Молоко 0,5% жирности", 37), ""), (food("Молоко 1,5 %, органическое", 47), ""), (food("Молоко обезжиренное", 35), ""),
    (food("Milk, whole, 3.25% milkfat, with added vitamin D", 60, portions: [.init(name: "1 cup", grams: 249)]), ""),
    (food("Яйцо утиное, сырое", 181), "egg duck"), (food("Яйца куриные, пастеризованные", 131), ""), (food("Яйца куриные, сухие", 564), ""),
    (food("Egg, whole, raw, fresh", 143, portions: [.init(name: "1 large", grams: 50), .init(name: "1 extra large", grams: 56)]), ""),
    (food("Рис, варёный", 171), ""), (food("Рис пропаренный, сырой", 358), ""), (food("Rice, white, long-grain, regular, cooked, enriched", 130), ""),
    (food("Зернистый творог, 5+", 76), "varskė"), (food("Cheese, cottage, creamed, large or small curd", 98), ""),
    (food("Салат кочанный, свежий", 14), ""), (food("Салат яичный с майонезом", 242), ""), (food("Bananas, raw", 89), ""), (food("Банан, свежий", 94), ""),
    (food("Мёд", 327), ""), (food("Honey", 304), ""), (food("Тунец в воде, консервы", 107), ""), (food("Beverages, water, tap, well", 0), ""),
])
private func found(_ text: String, _ language: AppLanguage = .ru, in c: Catalogue = russian, recent: [Food] = []) async -> [FoodLogDraft.Item] {
    var d = PhraseParser.draft(from: text, language: language)
    await d.findFoods(recent: recent) { try await c.search($0) }
    return d.items
}

@Suite struct PhraseTests {
    /// 39 phrases in three languages: amounts before and after the name, in words, in spoons and slices, none at all, meals, days, rows without commas.
    @Test func phrases() throws {
        let url = try #require(Bundle.module.url(forResource: "phrases", withExtension: "txt", subdirectory: "Fixtures"))
        var count = 0
        for line in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") where !line.hasPrefix("#") {
            let p = line.components(separatedBy: " | ")
            try #require(p.count == 3, "\(line)")
            let text = p[1].replacingOccurrences(of: "\\n", with: "\n"), language = try #require(AppLanguage(rawValue: p[0]))
            #expect(summary(PhraseParser.draft(from: text, language: language)) == p[2], "\(text)")
            count += 1
        }
        #expect(count == 39)
    }

    @Test func nothingToLog() {
        for text in ["", "   ", "\n\n", "200 г", "на завтрак", "...", "и, с", "12 34", "🍕"] {
            #expect(PhraseParser.draft(from: text, language: .ru).items.isEmpty, "\(text)")
        }
        let long = PhraseParser.draft(from: String(repeating: "яблоко 100 г, ", count: 5000), language: .ru)
        #expect(long.items.count == PhraseParser.maxItems)
    }
    /// A meal that was said is kept, the others go where the person is now; nothing without grams or a food is logged.
    /// "Log" pressed twice gives the same entries, and the diary takes an id once.
    @Test func aDraftKeepsTheIDsOfItsEntries() {
        let draft = PhraseParser.draft(from: "200 г творога 5% и 2 яйца на 160 ккал", language: .ru)
        var ready = draft
        for i in ready.items.indices { ready.items[i].select(quark); ready.items[i].setGrams(100) }
        let first = ready.entries(date: day("2026-12-10"), meal: .lunch), second = ready.entries(date: day("2026-12-10"), meal: .dinner)
        #expect(first.count == ready.items.count && first.map(\.id) == second.map(\.id))
        #expect(Set(first.map(\.id)).count == first.count)
        #expect(first.allSatisfy { $0.id == $0.id.lowercased() && UUID(uuidString: $0.id) != nil })
    }

    @Test func entriesOfADraft() {
        var d = PhraseParser.draft(from: "на обед творог 200 г и мёд", language: .ru)
        #expect(!d.canLog && d.items[1].problem == .noFood)
        d.items[0].select(quark)
        d.items[1].select(food("Мёд", 327))
        #expect(d.items[1].problem == .noGrams && !d.canLog)
        #expect(d.entries(date: day("2026-12-10"), meal: .snack).count == 1, "honey without an amount is not invented: the table knows only its spoons")
        d.items[1].setGrams(25)
        #expect(d.canLog && d.items[1].gramsOrigin == .edited && !d.items[1].needsCheck)
        let e = d.entries(date: day("2026-12-10"), meal: .snack).map(\.entry)
        #expect(e.map(\.meal) == [.lunch, .lunch] && e.map(\.grams) == [200, 25])
    }
    /// "обед 600 ккал": the person's own number, an entry without a food.
    @Test func saidCalories() {
        let d = PhraseParser.draft(from: "обед 600 ккал", language: .ru)
        #expect(d.canLog && d.totals.totals.kcal == 600)
        let e = d.entries(date: day("2026-12-10"), meal: .snack)[0].entry
        #expect(e.meal == .lunch && e.nutrients.kcal == 600 && e.nutrients.protein == nil)
    }

    // MARK: No amount

    /// "банан" is one, "кофе" a cup, the milk in it what goes into a cup: usual amounts to check, and the draft can be logged.
    /// Four items: the milk is the coffee's, not a glass of its own.
    @Test func unsaidAmounts() {
        var d = PhraseParser.draft(from: "200 г творога и банан, кофе с молоком", language: .ru)
        for (k, f) in [quark, food("Банан, свежий", 94), food("Кофе", 2, basis: .ml), food("Молоко 2,5%", 53, basis: .ml)].enumerated() { d.items[k].select(f) }
        #expect(d.canLog && d.items.map(\.grams) == [200, 120, 200, 30])
        #expect(d.items.map(\.gramsOrigin) == [.stated, .typical, .typical, .typical] && d.items.map(\.needsCheck) == [false, true, true, true])
        #expect(d.entries(date: day("2026-12-10"), meal: .breakfast).count == 4)
        // The example on the first screen is logged as it is said.
        var start = PhraseParser.draft(from: "Два яйца, тост и кофе", language: .ru)
        for (k, f) in [food("Яйцо", 143), food("Хлеб белый, тост", 290), food("Кофе", 2)].enumerated() { start.items[k].select(f) }
        #expect(start.canLog && start.items.map(\.grams) == [100, 30, 200])
    }
    /// The table does not know it: the product's own portion, a cup of a drink. Nobody knows: the person says, and what they set stays.
    @Test func unsaidAmountsOfOtherFoods() {
        var guacamole = PhraseParser.draft(from: "гуакамоле", language: .ru).items[0]
        #expect(guacamole.grams == nil && guacamole.problem == .noFood)
        guacamole.select(food("Guacamole", 155, portions: [.init(name: "1 serving", grams: 60)]))
        #expect(guacamole.grams == 60 && guacamole.gramsOrigin == .typical && guacamole.needsCheck)
        var kombucha = PhraseParser.draft(from: "комбуча", language: .ru).items[0]
        kombucha.select(food("Комбуча", 20, basis: .ml))
        #expect(kombucha.grams == 200 && kombucha.gramsOrigin == .typical)
        var d = PhraseParser.draft(from: "хлеб и мёд", language: .ru)
        d.items[0].select(food("Хлеб", 250))
        d.items[1].select(food("Мёд", 327))
        #expect(d.items[0].grams == 30 && d.items[1].grams == nil && d.items[1].problem == .noGrams && !d.canLog)
        d.items[1].setGrams(20)
        d.items[1].select(food("Honey", 304))
        #expect(d.items[1].grams == 20 && d.canLog && !d.items[1].needsCheck)
    }

    // MARK: Words for the search

    @Test func searchFindsOtherForms() {
        func asks(_ name: String, _ language: AppLanguage, finds text: String) -> Bool {
            WordForms.searchQueries(name, language).contains { q in q.split(separator: " ").allSatisfy(TextNormalizer.fold(text).contains) }
        }
        #expect(asks("творога", .ru, finds: "Творог 5%") && asks("варёных яиц", .ru, finds: "Варёное яйцо") && asks("помидоров", .ru, finds: "Томат свежий"))
        #expect(asks("куриной грудки", .ru, finds: "Куриная грудка") && asks("огурцов", .ru, finds: "Огурец") && asks("сливочного масла", .ru, finds: "Масло сливочное"))
        #expect(asks("varškės", .lt, finds: "Varškė 9 %") && asks("kiaušinių", .lt, finds: "Kiaušinis") && asks("obuolių sulčių", .lt, finds: "Obuolių sultys") && asks("medaus", .lt, finds: "Medus"))
        #expect(asks("strawberries", .en, finds: "Strawberry, raw") && asks("eggs", .en, finds: "Egg, whole") && asks("tomatoes", .en, finds: "Tomato"))
        #expect(WordForms.searchQueries("творога", .ru).first == "творога", "as it was said comes first")
        #expect(!WordForms.searchQueries("кофе без сахара", .ru).contains { $0.contains("сахар") })
    }

    // MARK: Which food is meant

    @Test func theOrdinaryFoodIsTaken() async {
        let i = await found("стакан молока, 2 яйца, банан, рис 100 г, вода 200 мл")
        #expect(i.map { $0.food?.per100.kcal } == [60, 143, 89, 130, 0])
        #expect(i[0].grams == 208 && i[1].grams == 100, "a glass is less than the American cup; an egg weighs what the catalogue says")
        #expect(i[1].gramsOrigin == .product && i[1].confidence == .medium && !i[1].needsCheck)
        #expect(i[2].grams == 120 && i[2].gramsOrigin == .typical && i[2].needsCheck, "a banana that was not counted is one")
        // Boiled and raw rice, whole and skimmed milk: worth a look.
        #expect(i[3].confidence == .low && i[3].needsCheck && i[0].confidence == .low)
        #expect(i.allSatisfy { $0.candidates.count <= FoodLogDraft.maxCandidates })
    }
    @Test func aNamedKindIsNotReplaced() async {
        let i = await found("молоко 0,5% 200 г, творог 9% 100 г, козье молоко 100 г, салат")
        #expect(i[0].food?.name == "Молоко 0,5% жирности")
        // However the decimals and the space are written, and never another percentage.
        for (text, name) in [("молоко 1.5% 200 мл", "Молоко 1,5 %, органическое"), ("молоко 1,5 % 200 мл", "Молоко 1,5 %, органическое"), ("200 мл молока 0.5 %", "Молоко 0,5% жирности"), ("молоко 2,5% 200 мл", nil)] as [(String, String?)] {
            let m = await found(text)[0]
            #expect(m.food?.name == name && !m.candidates.isEmpty, "\(text)")
        }
        #expect(i[1].food == nil && i[1].problem == .noFood && !i[1].candidates.isEmpty, "there is no 9 %: the person chooses")
        #expect(i[2].food?.name == "Козье молоко")
        #expect(i[3].food == nil && !i[3].candidates.isEmpty, "nobody knows what is in a salad")
    }
    @Test func ownFoodsComeFirst() async {
        let mine = food("Творог домашний", 155, mine: true), bought = food("Молоко Rokiškio 2,5%", 53, source: .openFoodFacts)
        var eaten = bought
        eaten.timesLogged = 12
        let i = await found("200 г творога, стакан молока", recent: [eaten, mine, food("Хлеб", 250)])
        #expect(i[0].food == mine && i[0].confidence == .high && !i[0].needsCheck)
        #expect(i[1].food == eaten && i[1].confidence == .high, "what this person drinks, not the catalogue's")
        // Offline the recent foods are all there is.
        let offline = await found("200 г творога, яблоко", in: Catalogue([], isOffline: true), recent: [mine])
        #expect(offline[0].food == mine && offline[1].food == nil && offline[1].problem == .noFood && offline[1].candidates.isEmpty)
    }
    @Test func aChoiceOfThePerson() async {
        let c = Catalogue([(food("Рис, варёный", 171), ""), (food("Рис шлифованный, сырой", 354), ""), (food("Банан, свежий", 94), "")])
        var d = PhraseParser.draft(from: "рис 100 г, обед 600 ккал, банан", language: .ru)
        await d.findFoods { try await c.search($0) }
        #expect(d.items[1].food == nil && d.items[1].nutrients?.kcal == 600, "said calories are not replaced by a food")
        let other = d.items[0].candidates[1]
        d.items[0].select(other)
        #expect(d.items[0].food == other && !d.items[0].needsCheck)
        d.items[2].setGrams(90)
        d.items[2].select(nil)
        #expect(d.items[2].grams == 90 && d.items[2].problem == .noFood)
        // A second search, after the connection is back, asks only for what has nothing yet and leaves the choices alone.
        let before = d, asked = await c.asked.count
        await d.findFoods { try await c.search($0) }
        #expect(d == before)
        let again = await c.asked.dropFirst(asked)
        #expect(!again.contains { $0.contains("рис") || $0.contains("банан") })
    }
    /// A foreign "meatball" of 19 g is no котлета: the app's own table wins over an odd portion, the person's own product never loses.
    @Test func portionsOfOtherFoods() async {
        let c = Catalogue([(food("Meatballs, frozen, Italian style", 286, portions: [.init(name: "3 pieces", grams: 56)]), "")])
        let i = await found("2 котлеты", in: c)
        #expect(i[0].grams == 160 && i[0].gramsOrigin == .typical && i[0].needsCheck)
        var own = i[0]
        own.select(food("Котлета", 250, mine: true, portions: [.init(name: "1 шт.", grams: 45)]))
        #expect(own.grams == 90 && own.gramsOrigin == .product)
        // Millilitres of a food counted in grams need its density, and a drink counted in ml does not.
        var honey = PhraseParser.draft(from: "20 мл мёда", language: .ru).items[0]
        honey.select(food("Мёд", 327))
        #expect(honey.grams == 28 && honey.gramsOrigin == .typical)
        var juice = PhraseParser.draft(from: "стакан сока", language: .ru).items[0]
        juice.select(food("Сок", 45, basis: .ml))
        #expect(juice.grams == 200)
    }
    @Test func cancelledSearch() async {
        let task = Task {
            var d = PhraseParser.draft(from: "молоко, рис, банан, яйцо, мёд, творог", language: .ru)
            await d.findFoods { q in try await Task.sleep(nanoseconds: 5_000_000_000); return try await russian.search(q) }
            return d
        }
        task.cancel()
        let d = await task.value
        #expect(d.items.count == 6 && d.items.allSatisfy { $0.food == nil })
    }

    // MARK: A model's answer

    @Test func interpretationIsChecked() {
        let said = "for breakfast 2 eggs, about 200 g of yogurt and some coffee"
        let d = FoodLogDraft(PhraseInterpretation(phrase: said, items: [
            .init(name: "eggs", amount: 2, unit: "piece"), .init(name: "yogurt", amount: 200, unit: "g"),
            .init(name: "coffee", amount: 250, unit: "ml"), .init(name: "orange juice", amount: 1, unit: "glass"),
        ]), language: .en)
        #expect(d.items.map(\.name) == ["eggs", "yogurt", "coffee"], "juice was never mentioned")
        #expect(d.source == .aiText && d.items.allSatisfy { $0.meal == .breakfast })
        #expect(d.items[0].grams == 100 && d.items[1].grams == 200)
        #expect(d.items[2].amount?.isApproximate == true && d.items[2].needsCheck, "250 ml were not said")
        #expect(d.items.allSatisfy { $0.estimate == nil }, "no calories from a model")
        // No amount from the model: what the phrase says, or a usual one.
        let usual = FoodLogDraft(PhraseInterpretation(phrase: "coffee with milk and banana, white toast", items: [
            .init(name: "coffee"), .init(name: "milk"), .init(name: "banana"), .init(name: "toast"),
        ]), language: .en)
        #expect(usual.items.map(\.grams) == [200, 30, 120, 30] && usual.items.allSatisfy { $0.gramsOrigin == .typical && $0.needsCheck })
        // Nonsense: the phrase is read without the model.
        let nonsense = FoodLogDraft(PhraseInterpretation(phrase: "2 eggs", items: [.init(name: "pizza", amount: 3, unit: "slice")]), language: .en)
        #expect(nonsense.items.map(\.name) == ["eggs"] && nonsense.source == .search)
        let odd = FoodLogDraft(PhraseInterpretation(phrase: "eggs", items: [.init(name: "eggs", amount: -.infinity), .init(name: "eggs", amount: 0, unit: "g")]), language: .en)
        #expect(odd.items.allSatisfy { $0.grams == nil && $0.gramsOrigin == .missing })
    }
    /// An estimate may be wrong by a digit: what cannot be is unknown.
    @Test func impossibleEstimates() {
        func item(_ grams: Double?, _ v: Nutrients) -> FoodLogDraft.Item { .init(name: "x", grams: grams, estimate: v) }
        #expect(item(100, Nutrients(kcal: 2500, protein: 10)).estimate == Nutrients(protein: 10), "more than pure fat")
        #expect(item(100, Nutrients(kcal: 300, protein: 80, fat: 40, carbs: 60)).estimate == Nutrients(kcal: 300))
        #expect(item(100, Nutrients(protein: 10, fat: 10, carbs: 10)).estimate?.kcal == 170, "counted from the macros")
        #expect(item(100, Nutrients(kcal: -5)).estimate == nil && item(nil, Nutrients(kcal: 600)).estimate?.kcal == 600)
        #expect(item(100, Nutrients(protein: 5)).problem == .unknownCalories)
    }
}
