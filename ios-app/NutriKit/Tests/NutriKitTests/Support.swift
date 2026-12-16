import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import NutriKit

func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}
func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T { try JSONDecoder().decode(T.self, from: fixture(name)) }

func day(_ s: String) -> DiaryDate { DiaryDate(s)! }
func moment(_ s: String) -> Date { Timestamp.parse(s)! }
func temporaryFolder() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("nutrikit-" + UUID().uuidString, isDirectory: true) }

let vilnius = TimeZone(identifier: "Europe/Vilnius")!
let quark = Food(id: "ffffffff-0000-4000-8000-000000000001", name: "Творог 5%", barcode: "4770000000017",
                 per100: Nutrients(kcal: 121, protein: 17, fat: 5, carbs: 2.7))
/// Knows its calories only.
let soup = Food(id: "ffffffff-0000-4000-8000-000000000009", name: "Суп", per100: Nutrients(kcal: 45))

/// A clock a test can move.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(_ s: String) { value = moment(s) }
    var now: Date {
        get { lock.lock(); defer { lock.unlock() }; return value }
        set { lock.lock(); defer { lock.unlock() }; value = newValue }
    }
    func advance(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

/// Answers by a script and remembers what was asked.
actor ScriptedTransport: HTTPTransport {
    private(set) var requests: [HTTPRequest] = []
    private var script: [@Sendable (HTTPRequest) throws -> HTTPResponse]
    init(_ script: [@Sendable (HTTPRequest) throws -> HTTPResponse]) { self.script = script }
    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        requests.append(request)
        guard !script.isEmpty else { throw URLError(.notConnectedToInternet) }
        return try script.removeFirst()(request)
    }
}
func answer(_ status: Int = 200, _ json: String = "{\"ok\":true}") -> @Sendable (HTTPRequest) throws -> HTTPResponse {
    { _ in HTTPResponse(status: status, body: Data(json.utf8)) }
}
func fails(_ code: URLError.Code) -> @Sendable (HTTPRequest) throws -> HTTPResponse { { _ in throw URLError(code) } }

func client(_ transport: HTTPTransport, tokens: TokenStore = MemoryTokenStore("ntr_st_test"), language: AppLanguage = .ru,
            onRefusal: (@Sendable (APIError, String) async -> Void)? = nil) -> APIClient {
    let app = AppInfo(version: "1.0.0", build: "12", system: "iOS 18.1")
    return APIClient(configuration: .init(baseURL: URL(string: "https://nutri.example/")!, app: app, language: language, retryDelays: [0, 0]),
                     transport: transport, tokens: tokens, onRefusal: onRefusal, sleep: { _ in })
}
func json(_ r: HTTPRequest?) throws -> [String: Any] {
    let body = try #require(r?.body)
    return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
}

/// A small diary server with the rules of core.ts that matter to the queue: ids from the phone, deleted entries, a day in every answer.
/// `fault` makes the next requests fail, before or after the work is done.
actor FakeServer: HTTPTransport {
    enum Fault: Sendable { case offline, lostAnswer, status(Int, String), html(Int) }
    struct Row: Sendable { var json: [String: JSONValue]; var deleted = false }

    var rows: [String: Row] = [:]
    var order: [String] = []
    var foods: [String: [String: JSONValue]] = [:]
    var weights: [String: Double] = [:]
    var recipes: [String: [String: JSONValue]] = [:]
    var recipeOrder: [String] = []
    /// false: a server before 0.6.0, which gives every new recipe an id of its own.
    var takesRecipeIDs = true
    var faults: [Fault] = []
    var alwaysOffline = false
    var consentRequired = false
    var validToken = "ntr_st_test"
    var users = ["ntr_st_test": "11111111-1111-4111-8111-111111111111"]
    var log: [String] = []
    var today = "2026-12-10"
    /// true: a server from 0.6.0 on, which adds vitamins to a day it is asked for with `nutrients=1`: 1 mg of iron in 100 g of anything.
    var knowsVitamins = false
    /// It is looking vitamins up right now.
    var isLookingUp = false
    /// What PATCH /me changes.
    var profile: [String: JSONValue] = ["locale": .string("ru"), "timezone": .string("Europe/Vilnius")]
    /// Runs before a request is answered.
    var onRequest: (@Sendable (String) async -> Void)?
    /// Runs when the answer is made and still on its way.
    var onAnswer: (@Sendable (String) async -> Void)?

    func set(faults: [Fault]) { self.faults = faults }
    func set(offline: Bool) { alwaysOffline = offline }
    func set(consentRequired: Bool) { self.consentRequired = consentRequired }
    func set(token: String, user: String) { validToken = token; users[token] = user }
    func set(onRequest: (@Sendable (String) async -> Void)?) { self.onRequest = onRequest }
    func set(onAnswer: (@Sendable (String) async -> Void)?) { self.onAnswer = onAnswer }
    func set(today: String) { self.today = today }
    func set(knowsVitamins: Bool, isLookingUp: Bool = false) { self.knowsVitamins = knowsVitamins; self.isLookingUp = isLookingUp }
    func set(takesRecipeIDs: Bool) { self.takesRecipeIDs = takesRecipeIDs }
    private func recipeJSON(_ id: String, _ body: [String: JSONValue]) -> [String: JSONValue] {
        var grams = 0.0
        if case .array(let items)? = body["items"] { for case .object(let i) in items { if case .number(let g)? = i["grams"] { grams += g } } }
        return ["id": .string(id), "name": body["name"]!, "servings": body["servings"]!, "yield_g": body["yield_g"] ?? .number(grams),
                "per100": .object(["kcal": .number(100)]), "items": body["items"]!, "created_at": .string("2026-12-10T11:40:00.000Z")]
    }
    private func recipe(_ r: HTTPRequest, _ parts: [String], _ body: [String: JSONValue]) -> HTTPResponse {
        func one(_ id: String) -> HTTPResponse { recipes[id].map { reply(200, ["recipe": .object($0)]) } ?? reply(404, ["error": .string("not_found")]) }
        guard parts.count > 1 else {
            if r.method == "GET" {
                return reply(200, ["recipes": .array(recipeOrder.reversed().compactMap { recipes[$0] }.map { r in .object(r.filter { $0.key != "items" }) })])
            }
            var id = LocalID.make()
            if takesRecipeIDs, case .string(let own)? = body["id"] { id = own }
            if recipes[id] == nil { recipes[id] = recipeJSON(id, body); recipeOrder.append(id) }
            return one(id)
        }
        let id = parts[1]
        guard recipes[id] != nil else { return one(id) }
        if r.method == "DELETE" { recipes[id] = nil; return reply(200, ["ok": .bool(true)]) }
        if r.method == "PUT" { recipes[id] = recipeJSON(id, body) }
        return one(id)
    }
    func clearLog() { log = [] }
    func text(ofProfile key: String) -> String? { if case .string(let s)? = profile[key] { s } else { nil } }
    func delete(_ id: String) { rows[id]?.deleted = true }
    func live(_ date: String) -> [[String: JSONValue]] {
        order.compactMap { rows[$0] }.filter { !$0.deleted && $0.json["date"] == .string(date) }.map(\.json)
    }
    func grams(_ id: String) -> Double? { if case .number(let v)? = rows[id]?.json["grams"] { v } else { nil } }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let path = request.url.path.replacingOccurrences(of: "/api/v1", with: "")
        let line = request.method + " " + path
        log.append(line)
        await onRequest?(line)
        if alwaysOffline { throw URLError(.notConnectedToInternet) }
        var lost = false
        if !faults.isEmpty {
            switch faults.removeFirst() {
            case .offline: throw URLError(.notConnectedToInternet)
            case .lostAnswer: lost = true
            case .status(let s, let code): return reply(s, ["error": .string(code), "message": .string("test")])
            case .html(let s): return HTTPResponse(status: s, body: Data("<html>Wi-Fi</html>".utf8))
            }
        }
        let r = handle(request, path)
        await onAnswer?(line)
        if lost { throw URLError(.timedOut) }
        return r
    }
    private func reply(_ status: Int, _ o: [String: JSONValue]) -> HTTPResponse {
        HTTPResponse(status: status, body: try! JSONEncoder().encode(JSONValue.object(o)))
    }
    private func dayJSON(_ date: String) -> JSONValue {
        let rows = live(date)
        let d = try! JSONDecoder().decode([DiaryEntry].self, from: JSONEncoder().encode(JSONValue.array(rows.map(JSONValue.object))))
        let day = DiaryDay(date: DiaryDate(date)!, today: DiaryDate(today)!, localTime: "13:40", timeZoneID: "Europe/Vilnius", entries: d,
                           goals: Goals(kcal: 2000, protein: 100, fat: 70, carbs: 240, validFrom: DiaryDate("2026-01-01")!))
        return try! JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(day))
    }
    private func handle(_ r: HTTPRequest, _ path: String) -> HTTPResponse {
        // The names of the nutrients need no sign-in.
        if path == "/nutrients" {
            let iron: [String: JSONValue] = ["code": .string("iron_mg"), "unit": .string("mg"), "group": .string("minerals"), "en": .string("Iron"),
                                             "ru": .string("Железо"), "lt": .string("Geležis")]
            return knowsVitamins ? reply(200, ["groups": .array([]), "nutrients": .array([.object(iron)])]) : reply(404, ["error": .string("not_found")])
        }
        guard let token = r.headers["Authorization"]?.replacingOccurrences(of: "Bearer ", with: ""), token == validToken, let user = users[token]
        else { return reply(401, ["error": .string("unauthorized"), "message": .string("Session expired")]) }
        if path == "/me", r.method == "GET" {
            return reply(200, ["user": .object(profile.merging(["id": .string(user), "email": .string("a@nutri.example")]) { $1 }),
                               "ai_enabled": .bool(false), "has_password": .bool(true), "consent_required": .bool(consentRequired)])
        }
        if path == "/me", r.method == "PATCH", let b = r.body, case .object(let change)? = try? JSONDecoder().decode(JSONValue.self, from: b) {
            profile.merge(change) { $1 }
            return reply(200, ["user": .object(profile)])
        }
        if path == "/me/consent" { consentRequired = false; profile["terms_accepted_at"] = .string("2026-12-10T11:40:00.000Z"); return reply(200, ["user": .object(["id": .string(user), "email": .string("")])]) }
        if path == "/me/consent/revoke" { consentRequired = true; return reply(200, ["ok": .bool(true)]) }
        if path == "/me" || path == "/auth/logout" { return reply(200, ["ok": .bool(true)]) }
        if consentRequired { return reply(403, ["error": .string("consent_required"), "message": .string("")]) }
        var body: [String: JSONValue] = [:]
        if let b = r.body, case .object(let o)? = try? JSONDecoder().decode(JSONValue.self, from: b) { body = o }
        let parts = path.split(separator: "/").map(String.init)
        func text(_ v: JSONValue?) -> String? { if case .string(let s)? = v { s } else { nil } }
        func number(_ v: JSONValue?) -> Double? { if case .number(let n)? = v { n } else { nil } }
        switch (r.method, parts.first ?? "") {
        case ("GET", "diary"):
            let date = URLComponents(url: r.url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "date" }?.value ?? today
            guard case .object(var o) = dayJSON(date) else { fatalError() }
            if knowsVitamins, r.url.query?.contains("nutrients=1") == true {
                let rows = live(date), iron = rows.reduce(0) { $0 + (number($1["grams"]) ?? 0) / 100 }
                o["entries"] = .array(rows.map { .object($0.merging(["micros": .object(["iron_mg": .number((number($0["grams"]) ?? 0) / 100)])]) { $1 }) })
                o["nutrients"] = .object(["iron_mg": .object(["value": .number(iron), "coverage": .number(1), "entries_known": .number(Double(rows.count)),
                                                              "entries_total": .number(Double(rows.count)), "percent": .number(iron * 10)])])
                o["norms"] = .object(["iron_mg": .object(["value": .number(10), "kind": .string("rda")])])
                o["nutrients_coming"] = .bool(isLookingUp)
            }
            return reply(200, o)
        case ("POST", "diary") where parts.count == 2:
            let date = text(body["date"]) ?? today
            guard case .array(let items)? = body["items"] else { return reply(400, ["error": .string("validation")]) }
            for case .object(var item) in items {
                let id = text(item["id"])!
                if rows[id] != nil { continue } // the repeat of a request that was already done
                if let f = text(item["food_id"]), foods[f] == nil, f.hasPrefix("new") || f.count != 36 { return reply(404, ["error": .string("not_found")]) }
                let g = number(item["grams"])
                item["date"] = .string(date)
                item["meal"] = body["meal"]
                item["source"] = body["source"]
                if case .array(let parts)? = item["components"] {
                    // A dish (server 0.10): the parts as they are now, the row their sum; a macro one part does not know is unknown.
                    let made: [[String: JSONValue]] = parts.compactMap { part in
                        guard case .object(var p) = part, let pg = number(p["grams"]) else { return nil }
                        if text(p["food_id"]) != nil {
                            p["name"] = .string("Творог 5%"); p["estimated"] = .bool(false)
                            for (k, v) in [("kcal", 121.0), ("protein_g", 17), ("fat_g", 5), ("carbs_g", 2.7)] {
                                p[k] = .number(NutritionMath.round(v * pg / 100, digits: k == "kcal" ? 0 : 1))
                            }
                        } else {
                            p["food_id"] = .null
                            p["micros"] = nil
                        }
                        return p
                    }
                    let weight = g ?? made.reduce(0) { $0 + (number($1["grams"]) ?? 0) }
                    for k in ["kcal", "protein_g", "fat_g", "carbs_g"] {
                        let all = made.map { number($0[k]) }
                        item[k] = all.contains(nil) ? .null : .number(all.reduce(0) { $0 + ($1 ?? 0) })
                    }
                    let guessed = made.contains { $0["estimated"] == .bool(true) }
                    item["components"] = .array(made.map(JSONValue.object))
                    item["grams"] = .number(weight); item["amount"] = .number(weight); item["unit"] = .string("g")
                    item["data_source"] = .string("dish"); item["estimated"] = .bool(guessed); item["parts_estimated"] = .bool(guessed)
                }
                if item["food_id"] != nil {
                    item["name"] = .string("Творог 5%")
                    for (k, v) in [("kcal", 121.0), ("protein_g", 17), ("fat_g", 5), ("carbs_g", 2.7)] {
                        item[k] = .number(k == "kcal" ? NutritionMath.round(v * g! / 100) : NutritionMath.round(v * g! / 100, digits: 1))
                    }
                }
                item["created_at"] = .string("2026-12-10T11:40:00.000Z")
                rows[id] = Row(json: item)
                order.append(id)
            }
            return reply(200, ["day": dayJSON(date), "entry_ids": .array([])])
        case ("PATCH", "diary"), ("DELETE", "diary"), ("POST", "diary"):
            let id = parts[2]
            guard var row = rows[id], row.deleted == (parts.last == "restore") else { return reply(404, ["error": .string("not_found")]) }
            if r.method == "DELETE" { row.deleted = true }
            if parts.last == "restore" { row.deleted = false }
            if r.method == "PATCH" {
                let macros = ["kcal", "protein_g", "fat_g", "carbs_g"]
                if case .array(let parts)? = row.json["components"] {
                    // The numbers of a dish are the sum of its parts; the parts follow its weight.
                    if macros.contains(where: { body[$0] != nil }) { return reply(400, ["error": .string("dish_nutrients"), "message": .string("test")]) }
                    if let g = number(body["grams"]), let old = number(row.json["grams"]), old > 0 {
                        row.json["components"] = .array(parts.map { part in
                            guard case .object(var p) = part else { return part }
                            for k in ["grams"] + macros { if let v = number(p[k]) { p[k] = .number(v * g / old) } }
                            return .object(p)
                        })
                        for k in macros { if let v = number(row.json[k]) { row.json[k] = .number(v * g / old) } }
                    }
                } else if let g = number(body["grams"]), let old = number(row.json["grams"]) {
                    for k in macros { if let v = number(row.json[k]) { row.json[k] = .number(NutritionMath.round(v * g / old, digits: k == "kcal" ? 0 : 1)) } }
                }
                for (k, v) in body { row.json[k] = v }
            }
            rows[id] = row
            return reply(200, ["day": dayJSON(text(row.json["date"])!)])
        case ("POST", "foods"):
            let id = text(body["id"])!
            if foods[id] == nil { foods[id] = body }
            var food = foods[id]!
            food["mine"] = .bool(true); food["source"] = .string("user"); food["per100"] = .object(body.filter { $0.key == "kcal" || $0.key.hasSuffix("_g") })
            return reply(200, ["food": .object(food), "warnings": .array([])])
        case ("POST", "weights"): weights[text(body["date"])!] = number(body["kg"]); return reply(200, ["ok": .bool(true)])
        case (_, "recipes"): return recipe(r, parts, body)
        case ("GET", "stats"): return HTTPResponse(status: 200, body: try! fixture("stats"))
        case ("GET", "progress") where parts.count == 2:
            let days = URLComponents(url: r.url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "days" }?.value.flatMap(Int.init)
            let first = days.map { DiaryDate(today)!.adding(days: 1 - $0).description } ?? ""
            let points = weights.filter { $0.key >= first }.sorted { $0.key < $1.key }.map { JSONValue.object(["date": .string($0.key), "value": .number($0.value), "trend": .number($0.value)]) }
            return reply(200, ["kind": .string("weight"), "points": .array(points)])
        case ("DELETE", "weights"): weights[parts[1]] = nil; return reply(200, ["ok": .bool(true)])
        default: return reply(404, ["error": .string("not_found"), "message": .string("No such endpoint")])
        }
    }
}

struct Phone {
    let root = temporaryFolder()
    let clock = TestClock("2026-12-10T11:40:00.000Z")
    let server = FakeServer()
    let userID = "11111111-1111-4111-8111-111111111111"

    func store(snapshots: SnapshotStore? = nil) throws -> DiaryStore {
        let clock = clock
        return try DiaryStore(userID: userID, api: client(server), storage: LocalStorage(root: root), clock: DiaryClock(timeZone: vilnius, now: { clock.now }),
                              snapshots: snapshots)
    }
    func session(tokens: TokenStore = MemoryTokenStore("ntr_st_test"), snapshots: SnapshotStore? = nil) throws -> NutriSession {
        let clock = clock
        return NutriSession(configuration: client(server).configuration, transport: server, tokens: tokens, storage: try LocalStorage(root: root),
                            snapshots: snapshots, now: { clock.now })
    }
    func quarkEntry(_ grams: Double = 200, _ date: String = "2026-12-10", meal: Meal = .breakfast) -> NewEntry {
        .food(quark, grams: grams, date: day(date), meal: meal)
    }
    var folder: URL { root.appendingPathComponent("accounts/\(userID)") }
}
