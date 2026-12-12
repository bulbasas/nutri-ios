import Foundation
import NutriKit
import Observation

/// The search of "Add" and of the ingredients of a recipe: the recent foods while nothing is typed, then the database of nutri, and without
/// a network the foods this phone knows. When the database has few foods for a name, packaged products of the shops (Open Food Facts) come
/// under them once the person has stopped typing: that database is free and is not asked at every letter.
///
///     .task(id: search.query) { await search.run(in: app.store) }
@MainActor @Observable
final class FoodSearch {
    enum State: Hashable {
        /// Nothing to look for: the recent foods are on the screen.
        case idle
        /// What was found before, or what the phone knows, is shown meanwhile.
        case searching
        case done
        case failed(String)
    }

    var query = ""
    private(set) var state: State = .idle
    private(set) var foods: [Food] = []
    /// Only the foods of this phone were looked through.
    private(set) var isFromPhone = false
    /// Products of the shops for the same words, under `foods`, which do not move when they come.
    private(set) var shopFoods: [Food] = []
    /// They are being asked for: "nothing found" and "create your own food" wait for them.
    private(set) var isAskingShops = false
    /// nil: not read yet.
    private(set) var recent: [Food]?
    private(set) var recentFailure: String?

    /// How long to wait for the next letter.
    @ObservationIgnored private let pause: Duration
    /// How long after the last letter the shops may be asked.
    @ObservationIgnored private let shopPause: Duration
    init(pause: Duration = .milliseconds(250), shopPause: Duration = .milliseconds(700)) {
        self.pause = pause
        self.shopPause = shopPause
    }
    /// Fewer foods of the database than this: the shops are asked too.
    static let few = 5

    var text: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// 8-14 digits are looked for as a barcode.
    var barcode: String? { Barcode.normalized(text) }
    var isIdle: Bool { text.count < 2 }
    /// The search is over and there is nothing to show.
    var foundNothing: Bool { state == .done && foods.isEmpty && shopFoods.isEmpty && !isAskingShops }
    /// Words that can be the name of a product: three letters and more; a barcode is looked up by itself.
    static func namesAProduct(_ text: String) -> Bool { text.filter(\.isLetter).count >= 3 && Barcode.normalized(text) == nil }

    func clear() {
        query = ""
        state = .idle
        foods = []
        shopFoods = []
        isAskingShops = false
    }

    // MARK: Recent foods

    func readRecent(from store: DiaryStore?) async {
        if let saved = await store?.recentFoods()?.value { recent = saved }
    }
    func refreshRecent(from store: DiaryStore?) async {
        guard let store else { return }
        do {
            recent = try await store.refreshRecentFoods()
            recentFailure = nil
        } catch {
            // The saved ones are still good.
            recentFailure = ErrorText.optional(error)
        }
    }

    /// The food with its last amount: the search says it since server 0.6.1; for an older one the recent foods do.
    func withLastAmount(_ food: Food) -> Food {
        guard food.lastGrams == nil, let last = recent?.first(where: { $0.id == food.id })?.lastGrams else { return food }
        var food = food
        food.lastGrams = last
        return food
    }
    /// What the capsule of a row logs: the last amount, else a usual portion, else 100.
    func quick(_ food: Food) -> PortionChoice { withLastAmount(food).quickAmount(.app) }
    func amount(of food: Food) -> Double { quick(food).grams }

    // MARK: Search

    /// Run it when `query` changes; the next run cancels this one.
    func run(in store: DiaryStore?) async {
        shopFoods = []
        isAskingShops = false
        guard !isIdle, let store else {
            state = .idle
            foods = []
            return
        }
        let asked = text, typed = ContinuousClock.now
        state = .searching
        // The own usual foods at once; the server's answer takes their place.
        let known = await store.knownFoods(matching: asked)
        guard !Task.isCancelled else { return }
        if !known.isEmpty { foods = known }
        do {
            try await Task.sleep(for: pause)
            let found = try await find(asked, in: store)
            guard !Task.isCancelled, asked == text else { return }
            foods = found.foods
            isFromPhone = found.isFromPhone
            state = .done
            if found.foods.count < Self.few, !found.isFromPhone, Self.namesAProduct(asked) { await askShops(asked, typed: typed, in: store) }
        } catch {
            guard !Task.isCancelled, asked == text, let reason = ErrorText.optional(error) else { return }
            foods = known
            state = .failed(reason)
        }
    }
    /// Without an answer, the foods of the database alone: nothing to say about it.
    private func askShops(_ asked: String, typed: ContinuousClock.Instant, in store: DiaryStore) async {
        isAskingShops = true
        defer { if asked == text { isAskingShops = false } }
        guard (try? await Task.sleep(until: typed.advanced(by: shopPause), clock: .continuous)) != nil,
              let more = try? await store.searchFoods(asked, shops: true), !Task.isCancelled, asked == text, !more.isFromPhone else { return }
        shopFoods = more.foods.filter { f in !foods.contains { $0.id == f.id } }
    }
    private func find(_ text: String, in store: DiaryStore) async throws -> FoodSearchResult {
        guard let code = Barcode.normalized(text) else { return try await store.searchFoods(text) }
        do {
            return FoodSearchResult(foods: try await store.food(barcode: code).map { [$0] } ?? [], isFromPhone: false)
        } catch let error as APIError where error.isConnection {
            return FoodSearchResult(foods: [], isFromPhone: true)
        }
    }
}
