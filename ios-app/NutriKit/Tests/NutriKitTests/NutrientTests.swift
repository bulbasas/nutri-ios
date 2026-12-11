import Foundation
import Testing
@testable import NutriKit

/// Vitamins and minerals. server_0_8.json: answers of server 0.8.0 for made-up accounts; nutrients_web.json: what the functions of
/// the site's Nutrients.tsx and i18n.ts make of the same answers. The phone has to say the same.
@Suite struct NutrientTests {
    private struct Web: Decodable {
        struct Row: Decodable { var code: String, value: Double?, percent: Double?, mark: Bool, blank: Bool }
        struct Other: Decodable { var group: String, rows: [String], key: [String] }
        struct Table: Decodable {
            var rows: [Row], counted: [String], reached: [String], furthest: [String], below: [String], none: [String]
            var rest: [String: [String]], others: [Other]
        }
        struct Origin: Decodable { var kind: String, share: Double, names: [String] }
        struct Numbers: Decodable { var values: [Double], en: [String], ru: [String], lt: [String] }
        struct Pairs: Decodable { var values: [[Double]], en: [String], ru: [String], lt: [String] }
        var day: Table, stats: Table, newcomer: Table, origins: [Origin], significant: Numbers, like: Pairs, percent: Numbers
    }
    private func server<T: Decodable>(_ key: String, _ type: T.Type = T.self) throws -> T {
        let all = try decode([String: JSONValue].self, "server_0_8")
        return try JSONDecoder().decode(T.self, from: JSONEncoder().encode(try #require(all[key], "\(key)")))
    }
    private func catalogue() throws -> NutrientCatalogue { try server("catalogue") }
    private func web() throws -> Web { try decode(Web.self, "nutrients_web") }

    private func check(_ t: NutrientTable, _ w: Web.Table) {
        #expect(t.rows.map(\.item.code) == w.rows.map(\.code))
        #expect(t.rows.map(\.value) == w.rows.map(\.value))
        #expect(t.rows.map(\.percent) == w.rows.map(\.percent))
        #expect(t.rows.map(\.isLowerBound) == w.rows.map(\.mark))
        #expect(t.rows.map(\.isBlank) == w.rows.map(\.blank))
        #expect(t.main.map(\.id) == w.counted)
        #expect(t.main.filter(\.isReached).map(\.id) == w.reached && t.reachedCount == w.reached.count)
        #expect(t.reachedCount(.vitamins) + t.reachedCount(.minerals) == t.reachedCount)
        #expect(t.furthest.map(\.id) == w.furthest)
        #expect(t.below.map(\.id) == w.below)
        #expect(t.unknown.map(\.id) == w.none)
        #expect(t.rest(.vitamins).map(\.id) == w.rest["vitamins"] && t.rest(.minerals).map(\.id) == w.rest["minerals"])
        #expect(t.others.map(\.group.rawValue) == w.others.map(\.group))
        #expect(t.others.map { $0.rows.map(\.id) } == w.others.map(\.rows) && t.others.map { $0.highlights.map(\.id) } == w.others.map(\.key))
    }

    @Test func theSameAsTheWebApp() throws {
        let cat = try catalogue(), w = try web()
        let day: DiaryDay = try server("day"), stats: PeriodStats = try server("stats"), newcomer: DiaryDay = try server("dayOfANewcomer")
        check(try #require(NutrientTable(cat, day: day)), w.day)
        check(try #require(NutrientTable(cat, stats: stats)), w.stats)
        check(NutrientTable(cat, sums: try #require(newcomer.nutrients), norms: try #require(newcomer.norms)), w.newcomer)
        let origins = NutrientOrigin.parts(of: day.entries)
        #expect(origins.map(\.kind.rawValue) == w.origins.map(\.kind) && origins.map(\.names) == w.origins.map(\.names))
        #expect(zip(origins, w.origins).allSatisfy { abs($0.share - $1.share) < 1e-9 })
        for (language, sig, like, percent) in [(AppLanguage.en, w.significant.en, w.like.en, w.percent.en), (.ru, w.significant.ru, w.like.ru, w.percent.ru),
                                               (.lt, w.significant.lt, w.like.lt, w.percent.lt)] {
            let n = NumberText(language)
            #expect(w.significant.values.map { n.significant($0) } == sig)
            #expect(w.like.values.map { n.like($0[0], norm: $0[1]) } == like)
            #expect(w.percent.values.map { n.percent($0) } == percent)
        }
    }
    @Test func unknownIsNeverZero() {
        let n = NumberText(.ru)
        #expect(n.significant(nil) == "—" && n.percent(nil, isLowerBound: true) == "—" && n.significant(nil, isLowerBound: true) == "—")
        #expect(n.percent(17, isLowerBound: true) == "≥\u{A0}17\u{A0}%" && n.significant(0.034, isLowerBound: true) == "≥\u{A0}0,034")
        #expect(n.like(1.26, norm: 1.2, isLowerBound: true) == "≥\u{A0}1,3" && NumberText(.en).percent(17, isLowerBound: true) == "≥\u{A0}17%")
    }

    @Test func realAnswers() throws {
        let day: DiaryDay = try server("day")
        #expect(day.entries.map(\.similar).map(\.names) == [[], ["Овсяные хлопья, цельнозерновые"], [], [],
                                                           ["Овсяные хлопья, цельнозерновые", "Молоко 2%, без добавленных витаминов A и D"], []])
        #expect(day.entries[4].similar.map(\.grams) == [13, 87] && day.entries[0].dataSource?.rawValue == "usda_sr" && day.entries[5].micros == nil)
        #expect(day.nutrients?["vitamin_d_ug"] == NutrientSum(value: 19.65, coverage: 0.3408, known: .entries(3, of: 6), percent: 98))
        #expect(day.nutrients?["iron_mg"]?.fromSimilar ?? 0 > 0 && !day.nutrientsComing)
        #expect(day.norms?["vitamin_d_ug"] == NutrientNorm(value: 20, upperLimit: 100, isAssumed: true))
        #expect(day.norms?["sodium_mg"]?.riskLimit == 2300 && day.norms?["retinol_ug"] == NutrientNorm(value: nil, upperLimit: 3000, isAssumed: true))
        let food: JSONValue = try server("food")
        guard case .object(let o) = food, let one = o["food"] else { Issue.record("no food"); return }
        #expect(try JSONDecoder().decode(Food.self, from: JSONEncoder().encode(one)).similar == [SimilarFood(name: "Овсяные хлопья, цельнозерновые", grams: 100)])

        let cat = try catalogue()
        #expect(cat.groups.count == 6 && cat.nutrients.count == 93 && cat.nutrients.filter(\.isCombined).count == 2)
        let b6 = try #require(cat.nutrients.first { $0.code == "vitamin_b6_mg" })
        #expect(b6.unit == .milligrams && b6.group == .vitamins && b6.name.inside(.ru).hasPrefix("витамин") && b6.name(.lt) != b6.name(.en))
        let stats: PeriodStats = try server("stats")
        #expect(stats.nutrients?["water_g"]?.known == .days(2, complete: 1, of: 2) && stats.nutrients?["water_g"]?.isLowerBound == true)

        // What is kept on the phone reads back the same.
        func again<T: Codable & Equatable>(_ v: T) throws -> Bool { try JSONDecoder().decode(T.self, from: JSONEncoder().encode(v)) == v }
        #expect(try again(day) && again(cat) && again(stats))
    }

    /// Older servers send none of it, and what cannot be read is left out: the day itself always opens.
    @Test func withoutVitamins() throws {
        let cat = try catalogue()
        let day: DiaryDay = try server("dayWithoutVitamins"), stats: PeriodStats = try server("statsWithoutVitamins")
        #expect(day.nutrients == nil && day.norms == nil && NutrientTable(cat, day: day) == nil && day.entries.allSatisfy { $0.micros == nil })
        #expect(day.entries[1].similar.count == 1, "which foods the vitamins are from is always there")
        #expect(stats.nutrients == nil && NutrientTable(cat, stats: stats) == nil)
        #expect(NutrientTable(cat, day: try server("dayOfANewcomer")) == nil, "nothing eaten, nothing to say")
        #expect(NutrientTable(cat, stats: try server("statsOfANewcomer")) == nil)
        let odd = try JSONDecoder().decode(DiaryDay.self, from: Data(#"""
        {"date":"2026-12-10","totals":{},"entries":[{"id":"a","date":"2026-12-10","name":"x","micros":{"iron_mg":"1.5","zinc_mg":null,"x":{}},"similar":[{"g":1},{"name":"Oats"}]}],
         "nutrients":{"iron_mg":{"value":null,"percent":"7"},"zinc_mg":5},"norms":[],"nutrients_coming":"?"}
        """#.utf8))
        #expect(odd.entries[0].micros == ["iron_mg": 1.5] && odd.entries[0].similar.names == ["Oats"])
        #expect(odd.nutrients?.keys.sorted() == ["iron_mg"] && odd.nutrients?["iron_mg"]?.value == nil && odd.norms == nil && !odd.nutrientsComing)
    }

    @Test func aRow() throws {
        let iron = NutrientCatalogue.Item(code: "iron_mg", name: .init(en: "Iron", ru: "Железо", lt: "Geležis"), unit: .milligrams, group: .minerals)
        func row(_ value: Double?, _ percent: Double?, known: Int = 2, of all: Int = 2, coverage: Double = 1, guess: Double = 0, _ norm: NutrientNorm? = .init(value: 10)) -> NutrientRow {
            NutrientRow(iron, sum: NutrientSum(value: value, coverage: coverage, fromEstimates: guess, known: .entries(known, of: all), percent: percent), norm: norm)
        }
        #expect(row(9.9, 99).isReached == false && row(10, 100).isReached && row(nil, nil).isReached == false)
        #expect(row(0, 0).value == 0 && !row(0, 0).isBlank, "everybody knows that there is none")
        let nothing = row(0, 0, known: 1, coverage: 0.5), little = row(0.01, 0, known: 1, coverage: 0.5)
        #expect(nothing.isBlank && nothing.value == nil && nothing.percent == nil && !nothing.isLowerBound && little.isBlank)
        let part = row(5, 50, known: 1, coverage: 0.5, guess: 1.2)
        #expect(part.isLowerBound && part.knownShare == 50 && part.estimated == 1.2 && row(5, 50).knownShare == nil && row(5, 50).estimated == nil)
        #expect(row(5, 50, known: 1, coverage: 0.996).knownShare == nil)
        #expect(row(46, 460, .init(value: 10, upperLimit: 45)).excess == .upperLimit(45) && row(45, 450, .init(value: 10, upperLimit: 45)).excess == nil)
        let sodium = NutrientNorm(value: 1500, riskLimit: 2300)
        #expect(row(2400, 160, sodium).excess == .riskLimit(2300) && !row(2400, 160, sodium).isCounted && row(1, 1).isCounted)
        #expect(!row(1, nil, nil).isCounted && !row(1, nil, .init(value: nil, upperLimit: 3)).isCounted && !NutrientRow(iron, sum: nil, norm: nil).isCounted)

        func entry(_ id: String, _ mg: Double?, similar: [SimilarFood] = []) -> DiaryEntry {
            DiaryEntry(id: id, date: day("2026-12-10"), meal: .lunch, name: id, amount: 100, unit: "g", grams: 100, nutrients: Nutrients(kcal: 100),
                       similar: similar, micros: mg.map { ["iron_mg": $0] })
        }
        let found = part.sources(in: [entry("a", 1), entry("b", nil), entry("c", 3, similar: [.init(name: "Oats")]), entry("d", 0), entry("e", 1)])
        #expect(found.map(\.id) == ["c", "a", "e"] && found.map(\.share) == [60, 20, 20] && found.map(\.isApproximate) == [true, false, false])
        #expect(part.sources(in: (0..<9).map { entry("\($0)", 1) }).count == 6 && nothing.sources(in: [entry("a", 1)]).isEmpty)
    }

    /// Estimated entries that nobody looked up, and an entry the server has not seen yet.
    @Test func origins() {
        func entry(_ name: String, _ kcal: Double?, _ source: DataSource?, estimated: Bool = false, micros: [String: Double]? = nil) -> DiaryEntry {
            DiaryEntry(id: name, date: day("2026-12-10"), meal: .lunch, name: name, amount: 1, unit: "serving", grams: nil, nutrients: Nutrients(kcal: kcal),
                       isEstimated: estimated, dataSource: source, micros: micros)
        }
        let parts = NutrientOrigin.parts(of: [entry("a", 100, .aiEstimate, micros: ["iron_mg": 1]), entry("b", 100, nil, estimated: true), entry("c", 200, .quick, estimated: true),
                                              entry("d", nil, .quick), entry("e", 0, .quick), entry("c", 100, nil)])
        #expect(parts.map(\.kind) == [.guess, .none] && parts.map(\.share) == [0.4, 0.6] && parts[1].names == ["c"])
        #expect(NutrientOrigin.parts(of: []).isEmpty && NutrientOrigin.parts(of: [entry("d", nil, .quick)]).isEmpty)
    }
}

@Suite struct NutrientStoreTests {
    /// The answer to a change has no vitamins: the old ones stay on the screen, then the day is read once more.
    @Test func vitaminsFollowTheChanges() async throws {
        let phone = Phone()
        await phone.server.set(knowsVitamins: true)
        let store = try phone.store()
        #expect(try await store.refreshDay().day.nutrients?["iron_mg"]?.value == 0)
        try await store.add([phone.quarkEntry(200)])
        #expect(await store.day().day.nutrients?["iron_mg"]?.value == 0, "not sent yet: the sums are the server's")
        #expect(await store.sync() == .done)
        let added = await store.day().day
        #expect(added.nutrients?["iron_mg"]?.value == 2 && added.entries[0].micros == ["iron_mg": 2] && added.norms?["iron_mg"]?.value == 10)

        // The second reading fails: what was known stays, in the proportion of the new weight.
        await phone.server.clearLog()
        try await store.update(added.entries[0], EntryChange(grams: 100))
        #expect(await store.day().day.entries[0].micros == ["iron_mg": 1])
        await phone.server.set(onAnswer: { [server = phone.server] line in if line.hasPrefix("PATCH") { await server.set(offline: true) } })
        #expect(await store.sync() == .done)
        let kept = await store.day().day
        #expect(kept.nutrients?["iron_mg"]?.value == 2 && kept.entries[0].micros == ["iron_mg": 1] && kept.entries[0].grams == 100)
        await phone.server.set(onAnswer: nil)
        await phone.server.set(offline: false)
        #expect(try await store.refreshDay().day.nutrients?["iron_mg"]?.value == 1)

        // Two changes in a row: one reading. A new start of the app finds the vitamins on the phone.
        await phone.server.clearLog()
        try await store.add([phone.quarkEntry(100), phone.quarkEntry(300)])
        await store.sync()
        #expect(await phone.server.log.filter { $0.hasPrefix("GET") } == ["GET /diary"])
        #expect(try await phone.store().day().day.nutrients?["iron_mg"]?.value == 5)
    }
    @Test func anOlderServerIsNotAskedTwice() async throws {
        let phone = Phone()
        let store = try phone.store()
        #expect(try await store.refreshDay().day.nutrients == nil)
        try await store.add([phone.quarkEntry()])
        await store.sync()
        #expect(await phone.server.log == ["GET /diary", "POST /diary/entries"])
        await #expect(throws: APIError(status: 404, code: .notFound)) { _ = try await store.nutrientCatalogue() }
    }
    @Test func whetherTheyAreComingIsNotRemembered() async throws {
        let phone = Phone()
        await phone.server.set(knowsVitamins: true, isLookingUp: true)
        let store = try phone.store()
        #expect(try await store.refreshDay().day.nutrientsComing)
        #expect(await store.day().day.nutrientsComing)
        #expect(try await phone.store().day().day.nutrientsComing == false, "after a new start nobody knows")
    }
    @Test func theNamesAreKept() async throws {
        let phone = Phone()
        await phone.server.set(knowsVitamins: true)
        let store = try phone.store()
        #expect(try await store.nutrientCatalogue().nutrients.map(\.code) == ["iron_mg"])
        #expect(try await phone.store().nutrientCatalogue().nutrients.count == 1)
        #expect(await phone.server.log == ["GET /nutrients"], "asked once a day")
        phone.clock.advance(90000)
        _ = try await store.nutrientCatalogue()
        #expect(await phone.server.log.count == 2)
        phone.clock.advance(90000)
        await phone.server.set(offline: true)
        #expect(try await store.nutrientCatalogue().nutrients.count == 1, "old names are better than none")
    }
    @Test func theRequestsAskForVitamins() async throws {
        let t = ScriptedTransport([answer(200, #"{"date":"2026-12-10","entries":[],"totals":{}}"#), answer(200, #"{"date":"2026-12-10","entries":[],"totals":{}}"#),
                                   answer(200, #"{"from":"2026-12-10","to":"2026-12-10","days":[]}"#), answer(200, #"{"groups":[],"nutrients":[]}"#)])
        let api = client(t)
        _ = try await api.day()
        _ = try await api.day(day("2026-12-09"))
        _ = try await api.stats(days: 30)
        _ = try await api.nutrientCatalogue()
        let asked = await t.requests
        #expect(asked.map { $0.url.path.replacingOccurrences(of: "/api/v1", with: "") + "?" + ($0.url.query ?? "") }
            == ["/diary?nutrients=1", "/diary?date=2026-12-09&nutrients=1", "/stats?days=30&nutrients=1", "/nutrients?"])
        #expect(asked[3].headers["Authorization"] == nil)
    }
}
