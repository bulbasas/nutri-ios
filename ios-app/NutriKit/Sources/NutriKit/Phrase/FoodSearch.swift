import Foundation

extension FoodLogDraft {
    static let maxCandidates = 8

    /// Looks for every food that has no candidates yet and ticks one when it is clear which is meant. Nothing throws: what was not found
    /// (or not asked, without a connection) stays with `problem == .noFood`.
    ///
    ///     var draft = PhraseParser.draft(from: text, language: .ru)
    ///     await draft.findFoods(recent: recent) { try await store.searchFoods($0).foods }
    ///
    /// Work on a local variable and assign it to the state of the view when it is done.
    /// - Parameter recent: the person's recent foods. Their own "творог" is meant before anybody else's.
    public mutating func findFoods(recent: [Food] = [], _ search: @escaping @Sendable (String) async throws -> [Food]) async {
        let jobs = items.filter { $0.candidates.isEmpty && $0.selectedFoodID == nil }
        var found: [UUID: FoodFinder.Result] = [:]
        await withTaskGroup(of: (UUID, FoodFinder.Result).self) { group in
            var next = jobs.makeIterator()
            func add() {
                guard !Task.isCancelled, let item = next.next() else { return }
                group.addTask { (item.id, await FoodFinder.find(item, recent: recent, search)) }
            }
            for _ in 0..<4 { add() }
            for await (id, result) in group { found[id] = result; add() }
        }
        for i in items.indices {
            guard let r = found[items[i].id], !r.foods.isEmpty else { continue }
            items[i].candidates = r.foods
            // The calories were said or estimated: another food's are not better.
            guard let best = r.foods.first, r.isClear, items[i].estimate == nil else { continue }
            items[i].suggest(best, r.isOwn ? .high : r.isDoubtful ? .low : .medium)
        }
    }
}

enum FoodFinder {
    struct Result: Sendable {
        var foods: [Food] = []
        /// The first one is what was said.
        var isClear = false
        var isOwn = false
        /// There are others by this name with quite different calories: boiled and raw rice, whole and skimmed milk.
        var isDoubtful = false
    }

    static func find(_ item: FoodLogDraft.Item, recent: [Food], _ search: @Sendable (String) async throws -> [Food]) async -> Result {
        let name = item.name
        // Only the recent ones that are about this food.
        let known = FoodMatcher.rank(recent, for: name, isOwn: true).filter { $0.score >= 0.75 }.map(\.food)
        let knownIDs = Set(known.map(\.id))
        var all = known
        func rank() -> [FoodMatcher.Match] { FoodMatcher.rank(all, for: name, own: knownIDs) }
        let glossary = FoodGlossary.entry(name, item.amount)
        var usual: Food?
        do {
            for (k, q) in item.searchQueries.prefix(5).enumerated() {
                all += try await search(q)
                // The second query finds other forms of the words, so the first is only enough for a food of the person's own.
                if let best = rank().first, best.isSure, best.isOwn || k > 0 { break }
            }
            if let glossary, !(rank().first.map { $0.isSure && $0.isOwn } ?? false) {
                usual = try await search(glossary.query).first { $0.per100.kcal != nil }
            }
        } catch {} // No connection: the recent foods are left.

        let ranked = rank()
        let least = max(0.4, (ranked.first?.score ?? 0) - 0.35)
        var r = Result(foods: ranked.filter { $0.score >= least }.map(\.food))
        if let best = ranked.first, best.isSure { r.isClear = true; r.isOwn = best.isOwn }
        if let usual, let glossary, !r.isOwn {
            r.foods.removeAll { $0.id == usual.id }
            if glossary.isPlain {
                r.foods.insert(usual, at: 0)
                r.isClear = true
            } else {
                r.foods.insert(usual, at: min(r.foods.count, 3))
            }
        }
        r.foods = Array(r.foods.prefix(FoodLogDraft.maxCandidates))
        if r.isClear, !r.isOwn, let kcal = r.foods.first?.per100.kcal {
            r.isDoubtful = ranked.contains { m in m.isKind && m.food.per100.kcal.map { abs($0 - kcal) > max(15, 0.25 * kcal) } ?? false }
        }
        return r
    }
}
