import Foundation

private struct TokenAnswer: Decodable { let token: String }
private struct UserAnswer: Decodable { let user: UserProfile }
private struct FoodAnswer: Decodable { let food: Food }
private struct FoodDetailsAnswer: Decodable { let food: FoodDetails }
private struct NormsAnswer: Decodable {
    let norms: [String: NutrientNorm]
    enum CodingKeys: String, CodingKey { case norms }
    init(from decoder: Decoder) throws { norms = try decoder.container(keyedBy: CodingKeys.self).byCode(.norms) ?? [:] }
}
private struct MaybeFoodAnswer: Decodable { let food: Food? }
private struct PhotoAnswer: Decodable {
    let id: String
    enum CodingKeys: String, CodingKey { case id = "photo_id" }
}
private struct RecipeAnswer: Decodable { let recipe: Recipe }
private struct FoodsAnswer: Decodable {
    let foods: [Food]
    enum CodingKeys: String, CodingKey { case foods }
    init(from decoder: Decoder) throws { foods = try decoder.container(keyedBy: CodingKeys.self).requiredList(.foods) }
}
private struct RecipesAnswer: Decodable {
    let recipes: [Recipe]
    enum CodingKeys: String, CodingKey { case recipes }
    init(from decoder: Decoder) throws { recipes = try decoder.container(keyedBy: CodingKeys.self).requiredList(.recipes) }
}
private struct ConnectionsAnswer: Decodable {
    let connections: [AIConnection]
    enum CodingKeys: String, CodingKey { case connections }
    init(from decoder: Decoder) throws { connections = try decoder.container(keyedBy: CodingKeys.self).requiredList(.connections) }
}
private struct AuditAnswer: Decodable {
    let actions: [AuditAction]
    enum CodingKeys: String, CodingKey { case actions }
    init(from decoder: Decoder) throws { actions = try decoder.container(keyedBy: CodingKeys.self).requiredList(.actions) }
}

/// An own food as the server saved it.
public struct SavedFood: Decodable, Hashable, Sendable {
    public var food: Food
    /// The server's texts in English; `FoodDraft.warnings` gives the same checks for the app's own texts.
    public var warnings: [String]
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        food = try c.decode(Food.self, forKey: AnyKey("food"))
        warnings = c.list(AnyKey("warnings"))
    }
}

/// A day inside another answer ({"day": {...}}), or the day itself.
struct DayAnswer: Decodable, Sendable {
    let day: DiaryDay?
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        if c.contains(AnyKey("day")) { day = c.maybe(AnyKey("day")) } else { day = try? DiaryDay(from: decoder) }
    }
}

extension APIClient {
    private func dayAnswer(_ method: String, _ path: String, body: Body = .none) async throws -> DiaryDay {
        let a: DayAnswer = try await send(method, path, body: body)
        guard let day = a.day else { throw APIError(status: 200, code: .badResponse, message: "no day in the answer") }
        return day
    }

    // MARK: Before sign-in

    public func config() async throws -> ServerConfig { try await send("GET", "/config", auth: false) }

    /// All sign-in calls return the session token. `NutriSession` stores it and opens the account.
    public func signIn(email: String, password: String) async throws -> String {
        let a: TokenAnswer = try await send("POST", "/auth/login", body: .json(.object(["email": .string(email), "password": .string(password)])), auth: false)
        return a.token
    }
    /// `nonce` is the raw value whose SHA-256 went into the Apple request (`AppleNonce`).
    public func signInWithApple(_ credential: AppleCredential) async throws -> String {
        let a: TokenAnswer = try await send("POST", "/auth/apple", body: .json(credential.body), auth: false)
        return a.token
    }
    /// Swaps the one-time code from `nutri://auth?login=` for a session; `verifier` proves that this app started the sign-in.
    public func exchange(code: String, verifier: String) async throws -> String {
        let a: TokenAnswer = try await send("POST", "/auth/exchange", body: .json(.object(["code": .string(code), "verifier": .string(verifier)])), auth: false)
        return a.token
    }
    /// The page to open in ASWebAuthenticationSession.
    public func googleSignInURL(challenge: String) -> URL { url("/auth/google/start", [("app", "ios"), ("challenge", challenge)]) }
    public func linkInfo(token: String) async throws -> LinkInfo { try await send("GET", "/auth/link", query: [("token", token)], auth: false) }
    /// Uses a one-time link: sets the password (10 to 200 characters) and signs in; other devices are signed out.
    public func setPassword(linkToken: String, password: String) async throws -> String {
        let a: TokenAnswer = try await send("POST", "/auth/set-password", body: .json(.object(["token": .string(linkToken), "password": .string(password)])),
                                            auth: false)
        return a.token
    }

    // MARK: The account (works without consent)

    public func me() async throws -> Me { try await send("GET", "/me") }
    /// Does not wait long: signing out on the phone must work without a network too.
    public func signOut() async throws { _ = try await data("POST", "/auth/logout", timeout: 8) }
    /// `current` is nil when the account has no password yet.
    public func changePassword(current: String?, new: String) async throws {
        var o: [String: JSONValue] = ["next": .string(new)]
        if let current { o["current"] = .string(current) }
        try await run("POST", "/auth/password", body: .json(.object(o)))
    }
    public func linkApple(_ credential: AppleCredential) async throws { try await run("POST", "/me/apple", body: .json(credential.body)) }
    /// Refused while Apple is the only way in.
    public func unlinkApple() async throws { try await run("DELETE", "/me/apple") }
    /// The page for ASWebAuthenticationSession. It only proves whose Google it is: nothing is linked before `linkGoogle`.
    public func googleLinkURL(challenge: String) -> URL {
        url("/auth/google/start", [("app", "ios"), ("link", "1"), ("next", "/profile"), ("challenge", challenge)])
    }
    /// The code from `nutri://auth?google_link=`; `verifier` proves that this app asked for it.
    public func linkGoogle(code: String, verifier: String) async throws {
        try await run("POST", "/me/google", body: .json(.object(["code": .string(code), "verifier": .string(verifier)])))
    }
    /// Refused while Google is the only way in.
    public func unlinkGoogle() async throws { try await run("DELETE", "/me/google") }
    public func giveConsent(_ marks: ConsentMarks) async throws -> UserProfile {
        let a: UserAnswer = try await send("POST", "/me/consent", body: .json(.object(["adult": .bool(marks.adult), "terms": .bool(marks.terms),
                                                                                       "health": .bool(marks.health)])))
        return a.user
    }
    /// Stops the processing of the diary and revokes every AI connection. Export and deletion keep working.
    public func revokeHealthConsent() async throws { try await run("POST", "/me/consent/revoke") }
    /// Everything the service keeps about the person, as a JSON file.
    public func exportData() async throws -> Data { try await data("GET", "/me/export", timeout: 120).body }
    /// Final. `NutriSession.deleteAccount` also clears the phone.
    public func deleteAccount() async throws { try await run("DELETE", "/me", body: .json(.object(["confirm": .string("DELETE")]))) }

    // MARK: Profile and goals

    public func updateProfile(_ change: ProfileChange) async throws -> UserProfile {
        let a: UserAnswer = try await send("PATCH", "/me", body: .json(change.body))
        return a.user
    }
    /// The targets count from today.
    public func setGoals(_ goals: Goals) async throws -> SavedGoals { try await send("PUT", "/goals", body: .json(goals.body)) }
    public func calculateGoals(_ input: GoalCalculation) async throws -> GoalSuggestion { try await send("POST", "/goals/calculate", body: .json(input.body)) }
    /// "Count activity" from today on (server 0.9.2). Between off and on the server moves the saved target to that of a sedentary person and back.
    func setActivityMode(_ mode: ActivityMode) async throws -> ActivityModeAnswer {
        try await send("PUT", "/goals/activity", body: .json(.object(["mode": .string(mode.rawValue)])))
    }
    /// The active energy of a day from the phone. Refused (409) for a day whose target does not count activity.
    func sendBurned(_ kcal: Double, on date: DiaryDate, from source: DayActivity.Source) async throws {
        try await run("PUT", "/activity/\(date)", body: .json(.object(["active_kcal": .number((kcal * 10).rounded() / 10), "source": .string(source.rawValue)])))
    }

    // MARK: Foods

    /// From two characters. The server matches parts of words: see `FoodSearchQuery` for words in an oblique case.
    /// - Parameter shops: also packaged products of the shops (Open Food Facts) by the same words, after the database's own, which stay as
    ///   they were. A free service: ask for them once the person has stopped typing and the own foods are few, never at every letter.
    ///   The server leaves them out without an error when they cannot be asked now.
    public func searchFoods(_ text: String, shops: Bool = false) async throws -> [Food] {
        let a: FoodsAnswer = try await send("GET", "/foods/search", query: [("q", text)] + (shops ? [("off", "1")] : []))
        return a.foods
    }
    public func recentFoods() async throws -> [Food] {
        let a: FoodsAnswer = try await send("GET", "/foods/recent")
        return a.foods
    }
    /// nil: neither the diary nor Open Food Facts knows the barcode.
    public func food(barcode: String) async throws -> Food? {
        let a: MaybeFoodAnswer = try await send("GET", "/foods/barcode/\(Self.escape(barcode))")
        return a.food
    }
    public func food(id: String) async throws -> Food {
        let a: FoodAnswer = try await send("GET", "/foods/\(Self.escape(id))")
        return a.food
    }
    /// The same card with the whole composition, the score and the source. An older server gives only the food.
    public func foodDetails(id: String) async throws -> FoodDetails {
        let a: FoodDetailsAnswer = try await send("GET", "/foods/\(Self.escape(id))")
        return a.food
    }
    /// "This is another food": the vitamins of similar foods go away from the food and from the diary, and are not looked up again.
    /// Own foods only; `not_found` for the others.
    public func refuseSimilar(foodID: String) async throws { try await run("DELETE", "/foods/\(Self.escape(foodID))/similar") }
    /// With an `id` made on the phone the request can be repeated safely.
    public func createFood(_ draft: FoodDraft, id: String? = nil) async throws -> SavedFood { try await send("POST", "/foods", body: .json(draft.body(id: id))) }
    /// Own foods only.
    public func updateFood(id: String, _ draft: FoodDraft) async throws -> SavedFood {
        try await send("PATCH", "/foods/\(Self.escape(id))", body: .json(draft.body()))
    }
    public func deleteFood(id: String) async throws { try await run("DELETE", "/foods/\(Self.escape(id))") }

    // MARK: The diary (the app normally goes through DiaryStore, which works offline)

    /// nil: today in the profile's time zone. With the vitamins, when the server has them.
    public func day(_ date: DiaryDate? = nil) async throws -> DiaryDay {
        try await send("GET", "/diary", query: (date.map { [("date", $0.description)] } ?? []) + [("nutrients", "1")])
    }
    func add(_ entry: NewEntry) async throws -> DiaryDay? { (try await send("POST", "/diary/entries", body: .json(entry.body)) as DayAnswer).day }
    func update(entryID: String, _ change: EntryChange) async throws -> DiaryDay? {
        (try await send("PATCH", "/diary/entries/\(Self.escape(entryID))", body: .json(change.body)) as DayAnswer).day
    }
    func delete(entryID: String) async throws -> DiaryDay? { (try await send("DELETE", "/diary/entries/\(Self.escape(entryID))") as DayAnswer).day }
    func restore(entryID: String) async throws -> DiaryDay? { (try await send("POST", "/diary/entries/\(Self.escape(entryID))/restore") as DayAnswer).day }
    func logWeight(_ kg: Double, on date: DiaryDate) async throws {
        try await run("POST", "/weights", body: .json(.object(["kg": .number(kg), "date": .string(date.description)])))
    }
    func deleteWeight(on date: DiaryDate) async throws { try await run("DELETE", "/weights/\(date)") }

    /// Copies a meal (or with nil the whole day) of another day. Not safe to repeat: each call copies again. `not_found`: nothing to copy.
    func copyMeal(from: DiaryDate, to: DiaryDate, meal: Meal?, toMeal: Meal?) async throws -> DiaryDay {
        var o: [String: JSONValue] = ["from_date": .string(from.description), "to_date": .string(to.description)]
        if let meal { o["meal"] = .string(meal.rawValue) }
        if let toMeal { o["to_meal"] = .string(toMeal.rawValue) }
        return try await dayAnswer("POST", "/diary/copy", body: .json(.object(o)))
    }
    func addExercise(title: String, kcal: Double, minutes: Double?, on date: DiaryDate) async throws -> DiaryDay {
        var o: [String: JSONValue] = ["title": .string(TextNormalizer.clean(title, max: 80)), "kcal": .number(kcal), "date": .string(date.description)]
        if let minutes { o["duration_min"] = .number(minutes) }
        return try await dayAnswer("POST", "/exercises", body: .json(.object(o)))
    }
    func deleteExercise(id: String) async throws -> DiaryDay { try await dayAnswer("DELETE", "/exercises/\(Self.escape(id))") }

    // MARK: Recipes

    public func recipes(matching text: String? = nil) async throws -> [Recipe] {
        let a: RecipesAnswer = try await send("GET", "/recipes", query: text.map { [("q", $0)] } ?? [])
        return a.recipes
    }
    /// With its ingredients.
    public func recipe(id: String) async throws -> Recipe {
        let a: RecipeAnswer = try await send("GET", "/recipes/\(Self.escape(id))")
        return a.recipe
    }
    /// With an `id` made on the phone a server from 0.6.0 on takes a repeat for what it is; an older one leaves the id out and gives its own,
    /// so a repeat would add a second recipe there. `DiaryStore.createRecipe` is safe with both.
    public func createRecipe(_ draft: RecipeDraft, id: String? = nil) async throws -> Recipe {
        var body = draft.body
        if let id, case .object(var o) = body { o["id"] = .string(id); body = .object(o) }
        let a: RecipeAnswer = try await send("POST", "/recipes", body: .json(body))
        return a.recipe
    }
    public func updateRecipe(id: String, _ draft: RecipeDraft) async throws -> Recipe {
        let a: RecipeAnswer = try await send("PUT", "/recipes/\(Self.escape(id))", body: .json(draft.body))
        return a.recipe
    }
    /// Only the photo; nil takes it off.
    public func setRecipePhoto(id: String, photoID: String?) async throws -> Recipe {
        let a: RecipeAnswer = try await send("PATCH", "/recipes/\(Self.escape(id))", body: .json(.object(["photo_id": .optional(photoID)])))
        return a.recipe
    }
    public func deleteRecipe(id: String) async throws { try await run("DELETE", "/recipes/\(Self.escape(id))") }

    // MARK: Progress

    public func progress() async throws -> ProgressReport { try await send("GET", "/progress") }
    public func series(_ kind: MetricSeries.Kind, _ period: MetricSeries.Period = .all) async throws -> MetricSeries {
        try await send("GET", "/progress/series", query: [("kind", kind.rawValue), ("days", period.query)])
    }
    static func statsDays(_ days: Int) -> Int { min(92, max(1, days)) }
    /// 1 to 92 days ending today.
    public func stats(days: Int) async throws -> PeriodStats {
        try await send("GET", "/stats", query: [("days", String(Self.statsDays(days))), ("nutrients", "1")])
    }
    /// Names, units and groups of all nutrients. `not_found`: a server without vitamins.
    public func nutrientCatalogue() async throws -> NutrientCatalogue { try await send("GET", "/nutrients", auth: false) }
    /// The daily norms for the sex and the age of the profile, by the codes of the nutrients.
    public func norms() async throws -> [String: NutrientNorm] {
        let a: NormsAnswer = try await send("GET", "/norms")
        return a.norms
    }
    /// "What fills the gaps": today, the meals of four weeks and the recipes that fit, all with their vitamins. Not kept: it is about this moment.
    public func gaps() async throws -> GapsSources { try await send("GET", "/gaps") }

    // MARK: Photos

    /// A JPEG of at most 12 MB; shrink a camera photo to about 1600 px first. Returns the id to attach to an entry or a recipe.
    public func uploadPhoto(_ jpeg: Data) async throws -> String {
        var f = MultipartForm()
        f.add("image", file: jpeg, filename: "photo.jpg", type: "image/jpeg")
        let a: PhotoAnswer = try await send("POST", "/photos", body: .form(f), timeout: 60)
        return a.id
    }
    /// The JPEG of one's own photo.
    public func photo(id: String) async throws -> Data { try await data("GET", "/photos/\(Self.escape(id))", timeout: 60).body }

    // MARK: The server's AI (only when `Me.aiEnabled`)

    public func analyzeLabel(_ jpeg: Data) async throws -> AIAnalysis { try await analyze("label", image: jpeg, text: nil) }
    /// A photo of a plate; `note` helps with weights and ingredients.
    public func analyzeMeal(_ jpeg: Data, note: String? = nil) async throws -> AIAnalysis { try await analyze("meal", image: jpeg, text: note) }
    public func analyzeText(_ text: String) async throws -> AIAnalysis { try await analyze("text", image: nil, text: text) }
    private func analyze(_ kind: String, image: Data?, text: String?) async throws -> AIAnalysis {
        var f = MultipartForm()
        f.add("kind", kind)
        if let text, !text.isEmpty { f.add("text", String(text.prefix(1000))) }
        if let image { f.add("image", file: image, filename: "photo.jpg", type: "image/jpeg") }
        return try await send("POST", "/ai/analyze", body: .form(f), timeout: 120)
    }
    public func aiUsage() async throws -> AIUsage { try await send("GET", "/ai/usage") }

    // MARK: AI connections

    public func connections() async throws -> [AIConnection] {
        let a: ConnectionsAnswer = try await send("GET", "/connections")
        return a.connections
    }
    public func revokeConnection(id: String) async throws { try await run("DELETE", "/connections/\(Self.escape(id))") }
    /// A personal key for an AI that cannot sign in by itself. Shown once.
    public func createKey(name: String, canWrite: Bool = true) async throws -> NewAIKey {
        try await send("POST", "/connections/keys", body: .json(.object(["name": .string(name), "write": .bool(canWrite)])))
    }
    public func auditLog() async throws -> [AuditAction] {
        let a: AuditAnswer = try await send("GET", "/audit")
        return a.actions
    }
}
