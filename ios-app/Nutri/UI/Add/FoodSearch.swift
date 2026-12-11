import Foundation
import NutriKit
import Observation

/// The search of "Add" and of the ingredients of a recipe: the recent foods while nothing is typed, then the database of nutri, and without
/// a network the foods this phone knows.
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
    /// nil: not read yet.
    private(set) var recent: [Food]?
    private(set) var recentFailure: String?

    /// How long to wait for the next letter.
    @ObservationIgnored private let pause: Duration
    init(pause: Duration = .milliseconds(250)) { self.pause = pause }

    var text: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// 8-14 digits are looked for as a barcode.
    var barcode: String? { Barcode.normalized(text) }
    var isIdle: Bool { text.count < 2 }
    /// The search is over and there is nothing to show.
    var foundNothing: Bool { state == .done && foods.isEmpty }

    func clear() {
        query = ""
        state = .idle
        foods = []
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
        guard !isIdle, let store else {
            state = .idle
            foods = []
            return
        }
        let asked = text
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
        } catch {
            guard !Task.isCancelled, asked == text, let reason = ErrorText.optional(error) else { return }
            foods = known
            state = .failed(reason)
        }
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
