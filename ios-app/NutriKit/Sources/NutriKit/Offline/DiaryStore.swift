import Foundation

/// A day for the screen: the last answer of the server with the unsent changes on top.
public struct DayState: Hashable, Sendable {
    public var day: DiaryDay
    /// When the server's part was loaded. nil: the server has never been asked about this day, only what was logged on this phone is here;
    /// say so instead of "nothing eaten".
    public var loadedAt: Date?
    /// Entries with a change the server does not have yet.
    public var pendingEntryIDs: Set<String>
    /// Changes of this day the server has refused. Show them in the journal with the reason, "Try again" and "Delete"; `totals` do not count them.
    public var rejected: [RejectedOperation]
    public init(day: DiaryDay, loadedAt: Date?, pendingEntryIDs: Set<String> = [], rejected: [RejectedOperation] = []) {
        self.day = day; self.loadedAt = loadedAt; self.pendingEntryIDs = pendingEntryIDs; self.rejected = rejected
    }
}

/// How an attempt to send the queue ended. Nothing is lost in any of the cases.
public enum SyncOutcome: Hashable, Sendable {
    /// The queue is empty. Refused changes, if any, are in `DiaryStore.rejected`.
    case done
    case offline
    /// The session is over: the queue waits for the same account to sign in again.
    case signInRequired
    case consentRequired
    /// No clear answer or a busy server: try again later.
    case postponed(APIError)
}

public enum StoreChange: Hashable, Sendable {
    case day(DiaryDate)
    /// The number of unsent changes, or the list of refused ones.
    case queue
    /// The snapshot for the widgets has been written: time for WidgetCenter.reloadAllTimelines().
    case snapshot
    case recentFoods, recipes, progress
}

public struct FoodSearchResult: Hashable, Sendable {
    public var foods: [Food]
    /// There is no connection: only foods seen on this phone before. Say so next to the list.
    public var isFromPhone: Bool
    public init(foods: [Food], isFromPhone: Bool) { self.foods = foods; self.isFromPhone = isFromPhone }
}

public enum StoreError: Error, Hashable, Sendable {
    /// The account was closed (sign-out): the screen that still holds this store is out of date.
    case closed
}

/// The diary of one account: what the server said last, kept on the phone, plus a queue of changes.
///
/// The way of a screen: show `day()` at once, then `refreshDay()`; change through `add`, `update`, `delete` ... (they return at once and
/// survive a crash), then `sync()`. Listen to `changes()` and read again.
public actor DiaryStore {
    public nonisolated let userID: String
    private let api: APIClient
    private let folder: URL
    private let queueFile: QueueFile
    private let snapshots: SnapshotStore?
    private var clock: DiaryClock
    private var queue: PendingQueue
    /// The queue's file was damaged and the copy before it is used: the last change may be missing.
    public nonisolated let recoveredQueue: Bool

    private var days: [DiaryDate: Cached<DiaryDay>] = [:]
    /// Grows with every newer picture of a day: an answer that was asked for earlier must not replace it.
    private var revisions: [DiaryDate: Int] = [:]
    private var running: Task<SyncOutcome, Never>?
    private var listeners: [UUID: AsyncStream<StoreChange>.Continuation] = [:]
    private var closed = false
    private var healthRun: Task<Void, Error>?
    /// Grow when a recipe or a weight was changed from here: an answer that was asked for earlier must not bring the old state back.
    private var recipeRevision = 0, weightRevision = 0
    /// New recipes whose answer got lost, by the id the app gave them. The server may have them.
    private var unconfirmedRecipes: [String: RecipeAttempt] = [:]
    /// Days whose entries have changed since the server worked out their vitamins.
    private var staleNutrients: Set<DiaryDate> = []
    private struct RecipeAttempt { var drafts: [RecipeDraft]; var since: Date; var known: Set<String> }
    static let keptDays = 60
    static let keptBarcodes = 500

    private struct KnownBarcode: Codable, Sendable { var food: Food; var at: Date }

    /// Throws when the files cannot be read now (a phone not unlocked since it was started). `NutriSession` creates the store for you.
    public init(userID: String, api: APIClient, storage: LocalStorage, clock: DiaryClock, snapshots: SnapshotStore? = nil) throws {
        self.userID = userID
        self.api = api
        self.clock = clock
        self.snapshots = snapshots
        folder = storage.folder(for: userID)
        queueFile = QueueFile(folder: folder)
        let loaded = try queueFile.load()
        queue = loaded.queue ?? PendingQueue()
        recoveredQueue = loaded.recovered
    }

    // MARK: Days

    public var today: DiaryDate { clock.today }
    public var currentMeal: Meal { clock.currentMeal }
    public var hour: Int { clock.hour }
    /// The profile's time zone changed.
    public func setTimeZone(id: String) { if let tz = TimeZone(identifier: id) { clock.timeZone = tz } }

    /// From the phone, without the network. nil: today.
    public func day(_ date: DiaryDate? = nil) -> DayState {
        let d = date ?? clock.today
        let cached = cachedDay(d)
        var base = cached?.value ?? DiaryDay(date: d, today: clock.today, timeZoneID: clock.timeZone.identifier, goals: knownGoals(on: d))
        // A day kept since yesterday must not call itself "today".
        base.today = clock.today
        let shown = base.applying(queue.operations.map(\.operation))
        return DayState(day: shown, loadedAt: cached?.savedAt, pendingEntryIDs: queue.pendingEntryIDs.intersection(shown.entries.map(\.id)),
                        rejected: queue.rejected.filter { $0.operation.operation.dates.contains(d) })
    }

    /// Asks the server and keeps the answer. Throws APIError; `day()` still works then.
    @discardableResult
    public func refreshDay(_ date: DiaryDate? = nil) async throws -> DayState {
        let d = date ?? clock.today
        for _ in 0..<3 {
            let before = revisions[d, default: 0]
            let fresh = try await api.day(d)
            try checkOpen()
            // A change went through while this answer was on its way: the answer may be from before it.
            guard revisions[d, default: 0] == before else { continue }
            save(fresh)
            emit(.day(d))
            break
        }
        return day(d)
    }

    private func cachedDay(_ date: DiaryDate) -> Cached<DiaryDay>? {
        if let c = days[date] { return c }
        guard !closed, let c = dayFile(date).loadOrDiscard(), c.value.date == date else { return nil }
        days[date] = c
        return c
    }
    private func dayFile(_ date: DiaryDate) -> DiskFile<DiaryDay> { file("days/\(date)") }
    private func file<T: Codable & Sendable>(_ name: String) -> DiskFile<T> { DiskFile(folder.appendingPathComponent(name + ".json")) }

    private func save(_ day: DiaryDay) {
        guard !closed else { return }
        let now = clock.now()
        if let id = day.timeZoneID { setTimeZone(id: id) }
        days[day.date] = Cached(value: day, savedAt: now)
        revisions[day.date, default: 0] += 1
        // The cache may fail to be written (a full disk): the diary still works from memory.
        try? dayFile(day.date).save(day, at: now)
        if let g = day.savedGoals, day.date >= clock.today || knownGoals(on: day.date) == nil { try? file("goals").save(g, at: now) }
        removeOldDays(except: day.date)
    }
    /// The days that were loaded longest ago go first, whatever their date: a person may be looking at a day of last year right now.
    private func removeOldDays(except current: DiaryDate) {
        let dir = folder.appendingPathComponent("days", isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        guard names.count > Self.keptDays else { return }
        let kept = names.compactMap { name -> (DiaryDate, Date)? in
            guard name.hasSuffix(".json"), let d = DiaryDate(String(name.dropLast(5))), d != current else { return nil }
            let saved = (try? FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent(name).path))?[.modificationDate] as? Date
            return (d, saved ?? .distantPast)
        }.sorted { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 < $1.1 }
        for (d, _) in kept.dropLast(Self.keptDays - 1) { dayFile(d).remove(); days[d] = nil }
    }
    private func knownGoals(on date: DiaryDate) -> Goals? {
        let f: DiskFile<Goals> = file("goals")
        guard !closed, let g = f.loadOrDiscard()?.value, g.validFrom.map({ $0 <= date }) ?? true else { return nil }
        return g
    }

    /// Today for the widgets. Written to the App Group by itself whenever today changes.
    public func snapshot() -> DiarySnapshot {
        let s = day()
        return DiarySnapshot(s.day, hasServerData: s.loadedAt != nil, timeZoneID: clock.timeZone.identifier, updatedAt: clock.now())
    }

    // MARK: Changes: shown at once, sent by sync()

    public func add(_ entries: [NewEntry]) throws { try change(entries.map(DiaryOperation.addEntry)) }
    /// `entry` as it is on the screen now.
    /// The calories and macros of a dish are not sent: they are the sum of its parts, the server would refuse the whole change.
    public func update(_ entry: DiaryEntry, _ edit: EntryChange) throws {
        let edit = entry.isDish ? edit.withoutNutrients : edit
        guard !edit.isEmpty else { return }
        try change([.updateEntry(base: entry, change: edit)])
    }
    public func delete(_ entry: DiaryEntry) throws { try change([.deleteEntry(entry)]) }
    /// "Undo" after `delete`, also before the deletion has been sent.
    public func restore(_ entry: DiaryEntry) throws { try change([.restoreEntry(entry)]) }
    /// Replaces the weight of that day. nil: today.
    public func logWeight(_ kg: Double, on date: DiaryDate? = nil) throws {
        try change([.logWeight(date: date ?? clock.today, kg: kg)])
        emit(.progress)
    }
    public func deleteWeight(on date: DiaryDate) throws {
        try change([.deleteWeight(date: date)])
        emit(.progress)
    }
    /// An own food that can be logged at once, also offline.
    public func createFood(_ draft: FoodDraft) throws -> Food {
        let food = draft.food(id: LocalID.make())
        try change([.createFood(id: food.id, draft: draft)])
        remember([food])
        return food
    }

    private func change(_ operations: [DiaryOperation]) throws {
        try checkOpen()
        var q = queue
        for op in operations { q.enqueue(op, at: clock.now()) }
        // First on the disk, then on the screen: what the person sees as logged survives a crash.
        try queueFile.save(q, at: clock.now())
        queue = q
        for d in operations.reduce(into: Set<DiaryDate>(), { $0.formUnion($1.dates) }) { emit(.day(d)) }
        emit(.queue)
    }

    // MARK: Sending

    public var pendingCount: Int { queue.operations.count }
    public var pendingWeights: [DiaryDate: FieldChange<Double>] { queue.pendingWeights }
    /// Changes the server has refused, with the reason. Show them: they are not in the diary.
    public var rejected: [RejectedOperation] { queue.rejected }
    public func retryRejected(_ id: UUID) throws { try changeRejected(id) { $0.retry(id, at: clock.now()) } }
    public func discardRejected(_ id: UUID) throws { try changeRejected(id) { $0.discard(id) } }

    private func changeRejected(_ id: UUID, _ edit: (inout PendingQueue) -> Void) throws {
        try checkOpen()
        guard let r = queue.rejected.first(where: { $0.id == id }) else { return }
        var q = queue
        edit(&q)
        try queueFile.save(q, at: clock.now())
        queue = q
        for d in ([r.operation] + r.dependents).reduce(into: Set<DiaryDate>(), { $0.formUnion($1.operation.dates) }) { emit(.day(d)) }
        emit(.queue)
    }

    /// Sends the queue in order, one change at a time. Call it after a change, when the app comes to the front and when the network returns.
    /// Calls at the same time share one run.
    @discardableResult
    public func sync() async -> SyncOutcome {
        if let running { return await running.value }
        let t = Task { await self.drain() }
        running = t
        return await t.value
    }

    private func drain() async -> SyncOutcome {
        defer { running = nil }
        var weightSent = false
        while !closed {
            guard let op = queue.operations.first else {
                // The sums of the vitamins are the server's: once everything is sent, the days that have them are read again.
                if let d = staleNutrients.popFirst() {
                    _ = try? await refreshDay(d)
                    continue
                }
                guard weightSent else { break }
                // While the report is on its way something new may come: look at the queue again.
                weightSent = false
                _ = try? await refreshProgress()
                continue
            }
            let before = op.maybeSent
            queue.willSend(op.id)
            persistQueue()
            let outcome: Result<DiaryDay?, Error>
            do { outcome = .success(try await perform(op.operation)) } catch { outcome = .failure(error) }
            if closed { return .done }
            switch outcome {
            case .success(let day):
                finish(op, day)
                if op.operation.weightDate != nil { weightSent = true }
            case .failure(let error):
                if let stop = handle(error, op, wasMaybeSent: before) { return stop }
            }
        }
        return .done
    }

    private func perform(_ operation: DiaryOperation) async throws -> DiaryDay? {
        switch operation {
        case .addEntry(let e): return try await api.add(e)
        case .updateEntry(let e, let change): return try await api.update(entryID: e.id, change)
        case .deleteEntry(let e): return try await api.delete(entryID: e.id)
        case .restoreEntry(let e): return try await api.restore(entryID: e.id)
        case .createFood(let id, let draft):
            let saved = try await api.createFood(draft, id: id)
            remember([saved.food])
            return nil
        case .logWeight(let d, let kg): try await api.logWeight(kg, on: d); return nil
        case .deleteWeight(let d): try await api.deleteWeight(on: d); return nil
        }
    }

    /// What a change has answered: the whole day, only without the vitamins.
    private func saveAnswer(_ day: DiaryDay) {
        save(cachedDay(day.date).map { day.keepingNutrients(of: $0.value) } ?? day)
    }

    /// The change is on the server. The day goes to the disk before the change leaves the queue: a crash in between only repeats the request.
    private func finish(_ op: PendingOperation, _ day: DiaryDay?) {
        let touched = op.operation.dates
        if let day { saveAnswer(day) }
        for d in touched where op.operation.weightDate == nil && cachedDay(d)?.value.nutrients != nil { staleNutrients.insert(d) }
        // The answer brings one day. The other one of a move, or the day when the answer had none, is worked out here.
        for d in touched where d != day?.date { if let c = cachedDay(d) { save(c.value.applying([op.operation])) } }
        queue.succeeded(op.id)
        persistQueue()
        switch op.operation {
        case .logWeight(let d, let kg): keepWeight(kg, on: d)
        case .deleteWeight(let d): keepWeight(nil, on: d)
        default: break
        }
        for d in touched { emit(.day(d)) }
        emit(.queue)
    }

    /// Returns how the run ends, or nil to go on with the next change.
    private func handle(_ error: Error, _ op: PendingOperation, wasMaybeSent before: Bool) -> SyncOutcome? {
        guard let e = error as? APIError else { return .postponed(APIError(code: .noAnswer)) }
        func notSent(_ outcome: SyncOutcome) -> SyncOutcome {
            queue.wasNotSent(op.id, before: before)
            persistQueue()
            return outcome
        }
        switch e.code {
        case .offline: return notSent(.offline)
        // An account that was switched off refuses everything: the changes wait, as for a session that ended.
        case .unauthorized, .accountDisabled: return notSent(.signInRequired)
        case .consentRequired: return notSent(.consentRequired)
        case .tokenUnavailable, .rateLimited: return notSent(.postponed(e))
        case .noAnswer, .badResponse, .unavailable: return .postponed(e)
        default: break
        }
        if e.status >= 500 || e.status < 400 {
            let hopeless = queue.serverFailed(op.id, at: clock.now())
            persistQueue()
            if !hopeless { return .postponed(e) }
        }
        if e.code == .notFound {
            switch op.operation {
            // Gone already: deleted on another device, or the answer to the first try got lost.
            case .deleteEntry: finish(op, nil); return nil
            // The first try may have worked; a restored entry cannot be restored again. The next refresh shows how it is.
            case .restoreEntry where before: finish(op, nil); return nil
            default: break
            }
        }
        if (e.code == .idTaken && queue.takeNewID(op.id)) || (e.code == .notFound && queue.takeOffPhoto(op.id, wasMaybeSent: before)) {
            persistQueue()
            for d in op.operation.dates { emit(.day(d)) }
            return nil
        }
        queue.wasRejected(op.id, e, at: clock.now())
        persistQueue()
        if case .createFood(let id, _) = op.operation { forget(food: id) }
        for d in op.operation.dates { emit(.day(d)) }
        emit(.queue)
        return nil
    }

    /// While sending, a failed write is not an error for the person: the older file only means that something is sent twice.
    private func persistQueue() { if !closed { try? queueFile.save(queue, at: clock.now()) } }

    // MARK: Only with a network (repeating them would double things)

    /// Copies a meal (nil: the whole day) from one day to another. `not_found`: nothing to copy there.
    public func copyMeal(_ meal: Meal?, from: DiaryDate, to: DiaryDate, as toMeal: Meal? = nil) async throws -> DayState {
        try await sendChanges(of: [from, to])
        let copied = keep(try await api.copyMeal(from: from, to: to, meal: meal, toMeal: toMeal))
        // What was copied brings its vitamins. Without this answer the copy is there all the same.
        return copied.day.nutrients == nil ? copied : (try? await refreshDay(copied.day.date)) ?? copied
    }
    public func addExercise(title: String, kcal: Double, minutes: Double? = nil, on date: DiaryDate) async throws -> DayState {
        keep(try await api.addExercise(title: title, kcal: kcal, minutes: minutes, on: date))
    }
    public func deleteExercise(_ exercise: Exercise) async throws -> DayState { keep(try await api.deleteExercise(id: exercise.id)) }
    /// The targets count from today.
    public func setGoals(_ goals: Goals) async throws -> SavedGoals {
        let saved = try await api.setGoals(goals)
        if !closed, let g = saved.goals {
            try? file("goals").save(g, at: clock.now())
            if var c = cachedDay(clock.today)?.value { c.setGoals(g); save(c); emit(.day(c.date)) }
        }
        return saved
    }
    /// "Count activity" from today on. Today keeps what was burned, and it is added again when it counts.
    public func setActivityMode(_ mode: ActivityMode) async throws -> ActivityModeAnswer {
        let answer = try await api.setActivityMode(mode)
        if !closed, let g = answer.goals {
            try? file("goals").save(g, at: clock.now())
            if var c = cachedDay(clock.today)?.value { c.setGoals(g); save(c); emit(.day(c.date)) }
        }
        return answer
    }
    /// What the phone counted for a kept day whose target counts activity, when it is new to the day. The server takes it first, so a figure that
    /// did not go through is sent again next time. Returns whether the day changed.
    @discardableResult
    public func takeBurned(_ kcal: Double, on date: DiaryDate, from source: DayActivity.Source) async throws -> Bool {
        guard let kept = cachedDay(date)?.value, let a = kept.activity else { return false }
        if a.source == source, let known = a.burnedKcal, abs(known - kcal.rounded()) < 1 { return false }
        try await api.sendBurned(kcal, on: date, from: source)
        try checkOpen()
        guard var c = cachedDay(date)?.value else { return false }
        c.takeBurned(kcal, from: source)
        save(c)
        emit(.day(date))
        return true
    }

    private func keep(_ day: DiaryDay) -> DayState {
        saveAnswer(day)
        emit(.day(day.date))
        return self.day(day.date)
    }
    /// The server copies what it has, so unsent changes of these days go first.
    private func sendChanges(of dates: Set<DiaryDate>) async throws {
        let outcome = await sync()
        guard queue.operations.contains(where: { !$0.operation.dates.isDisjoint(with: dates) }) else { return }
        switch outcome {
        case .signInRequired: throw APIError(status: 401, code: .unauthorized)
        case .consentRequired: throw APIError(status: 403, code: .consentRequired)
        case .postponed(let e): throw e
        case .done, .offline: throw APIError(code: .offline)
        }
    }

    // MARK: Foods, recipes, progress

    public func recentFoods() -> Cached<[Food]>? { closed ? nil : file("recent-foods").loadOrDiscard() }
    @discardableResult
    public func refreshRecentFoods() async throws -> [Food] {
        let foods = try await api.recentFoods()
        try checkOpen()
        try? file("recent-foods").save(foods, at: clock.now())
        remember(foods)
        emit(.recentFoods)
        return foods
    }

    public func recipes() -> Cached<[Recipe]>? { closed ? nil : file("recipes").loadOrDiscard() }
    @discardableResult
    public func refreshRecipes() async throws -> [Recipe] {
        var recipes: [Recipe] = []
        for _ in 0..<3 {
            let before = recipeRevision
            recipes = try await api.recipes()
            try checkOpen()
            // One was added or deleted while this answer was on its way.
            guard recipeRevision == before else { continue }
            try? file("recipes").save(recipes, at: clock.now())
            // Opened recipes that no longer exist go too.
            let ids = Set(recipes.map(\.id)), details: DiskFile<[String: Recipe]> = file("recipe-details")
            if let d = details.loadOrDiscard()?.value { try? details.save(d.filter { ids.contains($0.key) }, at: clock.now()) }
            emit(.recipes)
            return recipes
        }
        return self.recipes()?.value ?? recipes
    }
    /// With the ingredients if it was opened before, else as in the list.
    public func recipe(id: String) -> Recipe? {
        let details: DiskFile<[String: Recipe]> = file("recipe-details")
        return closed ? nil : details.loadOrDiscard()?.value[id] ?? recipes()?.value.first { $0.id == id }
    }
    @discardableResult
    public func refreshRecipe(id: String) async throws -> Recipe {
        let before = recipeRevision
        let r = try await api.recipe(id: id)
        try checkOpen()
        if recipeRevision == before { keepDetails(of: r) }
        return r
    }
    private func keepDetails(of r: Recipe) {
        let f: DiskFile<[String: Recipe]> = file("recipe-details")
        var all = f.loadOrDiscard()?.value ?? [:]
        all[r.id] = r
        try? f.save(all, at: clock.now())
    }

    /// Needs the network. `id` is made by the screen once for the recipe being written (`LocalID.make()`) and stays the same until it is saved:
    /// after a lost answer "Save" again finds the recipe the server already has, also when something was changed in between. Show the recipe
    /// that comes back by its own `id`: a server before 0.6.0 gives another one.
    public func createRecipe(_ draft: RecipeDraft, id: String) async throws -> Recipe {
        try checkOpen()
        let before = unconfirmedRecipes[id]
        var attempt = before ?? RecipeAttempt(drafts: [], since: clock.now(), known: Set((recipes()?.value ?? []).map(\.id)))
        var saved: Recipe?
        if let before { saved = try await recipeOnServer(id, before) }
        // The server has an earlier state of it, or one of several.
        let isCurrent = attempt.drafts.allSatisfy { $0.body == draft.body }
        if !isCurrent || attempt.drafts.isEmpty { attempt.drafts.append(draft) }
        unconfirmedRecipes[id] = attempt
        do {
            if let found = saved {
                if !isCurrent { saved = try await api.updateRecipe(id: found.id, draft) }
            } else { saved = try await api.createRecipe(draft, id: id) }
        } catch {
            // A clear "no", or the request never left: only the attempts before this one are in doubt.
            if let e = error as? APIError, e.code == .offline || e.code == .tokenUnavailable || (400..<500).contains(e.status) { unconfirmedRecipes[id] = before }
            throw error
        }
        guard let recipe = saved else { throw APIError(code: .badResponse) }
        unconfirmedRecipes[id] = nil
        try checkOpen()
        recipeRevision += 1
        if let list = recipes() {
            var row = recipe
            row.items = nil
            try? file("recipes").save([row] + list.value.filter { $0.id != recipe.id }, at: list.savedAt)
        }
        keepDetails(of: recipe)
        emit(.recipes)
        return recipe
    }
    /// What became of an attempt without an answer. nil: the server does not have it.
    private func recipeOnServer(_ id: String, _ attempt: RecipeAttempt) async throws -> Recipe? {
        do { return try await api.recipe(id: id) } catch let e as APIError where e.code == .notFound {
            // A server before 0.6.0 has given it an id of its own: it is the new one that looks the same.
            let twin = try await api.recipes().first { r in
                !attempt.known.contains(r.id) && r.loggedBy == nil && (r.createdAt.map { $0 > attempt.since.addingTimeInterval(-600) } ?? true)
                    && attempt.drafts.contains { $0.looksLike(r) }
            }
            // The list comes without the ingredients.
            return if let twin { try await api.recipe(id: twin.id) } else { nil }
        }
    }
    /// Needs the network. The recipe is gone from the phone at once; what is already in the diary stays. Deleted elsewhere before: not an error.
    public func deleteRecipe(id: String) async throws {
        try checkOpen()
        do { try await api.deleteRecipe(id: id) } catch let e as APIError where e.code == .notFound {}
        try checkOpen()
        recipeRevision += 1
        // The rest of the list is as old as it was.
        if let list = recipes() { try? file("recipes").save(list.value.filter { $0.id != id }, at: list.savedAt) }
        let details: DiskFile<[String: Recipe]> = file("recipe-details")
        if let d = details.loadOrDiscard() { try? details.save(d.value.filter { $0.key != id }, at: d.savedAt) }
        emit(.recipes)
    }

    /// The names of the nutrients: from the phone while they are fresh (a day), else from the server, and the old ones when it does not answer.
    /// Throws `not_found` for a server without vitamins.
    public func nutrientCatalogue() async throws -> NutrientCatalogue {
        try checkOpen()
        let f: DiskFile<NutrientCatalogue> = file("nutrient-catalogue"), kept = f.loadOrDiscard()
        if let kept, abs(clock.now().timeIntervalSince(kept.savedAt)) < 86400 { return kept.value }
        do {
            let fresh = try await api.nutrientCatalogue()
            try checkOpen()
            try? f.save(fresh, at: clock.now())
            return fresh
        } catch {
            if let kept, !closed { return kept.value }
            throw error
        }
    }

    /// The daily norms of the profile: from the server, else the last ones on the phone. They follow the sex and the age, so they are asked
    /// every time and kept only for a card opened without a network.
    public func norms() async throws -> [String: NutrientNorm] {
        try checkOpen()
        let f: DiskFile<[String: NutrientNorm]> = file("norms")
        do {
            let fresh = try await api.norms()
            try checkOpen()
            try? f.save(fresh, at: clock.now())
            return fresh
        } catch {
            if let kept = f.loadOrDiscard(), !closed { return kept.value }
            throw error
        }
    }

    /// The last report; weights of the queue are in `pendingWeights`.
    public func progress() -> Cached<ProgressReport>? { closed ? nil : file("progress").loadOrDiscard() }
    @discardableResult
    public func refreshProgress() async throws -> ProgressReport {
        let p = try await api.progress()
        try checkOpen()
        try? file("progress").save(p, at: clock.now())
        emit(.progress)
        return p
    }

    // The charts. `savedAt`: "as it was at ...". Refreshing them is not announced by `changes()`: the answer goes to who asked.

    /// The days of the last `refreshStats` with the same number of days. They end at `to`: the days after it are not known here, not empty.
    public func stats(days: Int) -> Cached<PeriodStats>? { closed ? nil : statsFile(days).loadOrDiscard() }
    @discardableResult
    public func refreshStats(days: Int) async throws -> PeriodStats {
        let s = try await api.stats(days: days)
        try checkOpen()
        try? statsFile(days).save(s, at: clock.now())
        return s
    }
    private func statsFile(_ days: Int) -> DiskFile<PeriodStats> { file("charts/stats-\(APIClient.statsDays(days))") }

    /// The points of the last `refreshSeries` of the same kind and period. Weights sent since then are in it; the unsent ones are in `pendingWeights`.
    public func series(_ kind: MetricSeries.Kind, _ period: MetricSeries.Period = .all) -> Cached<MetricSeries>? {
        closed ? nil : seriesFile(kind, period.query).loadOrDiscard()
    }
    @discardableResult
    public func refreshSeries(_ kind: MetricSeries.Kind, _ period: MetricSeries.Period = .all) async throws -> MetricSeries {
        var s = MetricSeries(kind: kind, points: [])
        for _ in 0..<3 {
            let before = weightRevision
            s = try await api.series(kind, period)
            try checkOpen()
            guard kind != .weight || weightRevision == before else { continue }
            try? seriesFile(kind, period.query).save(s, at: clock.now())
            break
        }
        return s
    }
    private func seriesFile(_ kind: MetricSeries.Kind, _ period: String) -> DiskFile<MetricSeries> { file("charts/\(LocalStorage.safeName(kind.rawValue))-\(period)") }

    /// A weight that has reached the server leaves the queue, so the kept charts take it: without a network it would be nowhere.
    private func keepWeight(_ kg: Double?, on date: DiaryDate) {
        guard !closed else { return }
        weightRevision += 1
        let prefix = MetricSeries.Kind.weight.rawValue + "-"
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("charts").path)) ?? []
        for name in names where name.hasPrefix(prefix) && name.hasSuffix(".json") {
            let period = String(name.dropFirst(prefix.count).dropLast(5)), f = seriesFile(.weight, period)
            guard let c = f.loadOrDiscard() else { continue }
            if let n = Int(period), date < clock.today.adding(days: 1 - n) { continue }
            var points = c.value.points.filter { $0.date != date }
            if let kg { points.append(SeriesPoint(date: date, value: kg)) }
            points.sort { $0.date < $1.date }
            // The smoothed line changes from here on: unknown until the server has worked it out again.
            for i in points.indices where points[i].date >= date { points[i].trend = nil }
            try? f.save(MetricSeries(kind: .weight, points: points), at: c.savedAt)
        }
    }

    /// Asks the server; without a connection, products this phone has seen before. nil: nobody knows the barcode, offer to add the product.
    public func food(barcode: String) async throws -> Food? {
        guard let code = Barcode.normalized(barcode) else { throw APIError(status: 400, code: .badRequest, message: "barcode must be 8-14 digits") }
        do {
            guard let f = try await api.food(barcode: code) else { return knownFood(barcode: code) }
            remember([f], as: code)
            return f
        } catch let e as APIError where e.isConnection || [.barcodeServiceDown, .rateLimited, .serverError].contains(e.code) {
            if let f = knownFood(barcode: code) { return f }
            throw e
        }
    }
    /// Without the network.
    public func knownFood(barcode: String) -> Food? {
        guard let code = Barcode.normalized(barcode) else { return nil }
        return barcodes()[Barcode.key(code)]?.food
    }
    /// Asks the server; without a connection, looks among the foods this phone knows. `shops`: see `APIClient.searchFoods(_:shops:)`.
    public func searchFoods(_ text: String, shops: Bool = false) async throws -> FoodSearchResult {
        do { return FoodSearchResult(foods: try await api.searchFoods(text, shops: shops), isFromPhone: false) } catch let e as APIError where e.isConnection {
            return FoodSearchResult(foods: knownFoods(matching: text), isFromPhone: true)
        }
    }
    /// A search among the foods this phone knows, for when there is no network. The last used first.
    public func knownFoods(matching text: String) -> [Food] {
        let words = TextNormalizer.words(text)
        guard !words.isEmpty else { return [] }
        var seen = Set<String>()
        return ((recentFoods()?.value ?? []) + barcodes().values.sorted { $0.at > $1.at }.map(\.food)).filter { f in
            let name = TextNormalizer.words(f.name).joined(separator: " ")
            return words.allSatisfy(name.contains) && seen.insert(f.id).inserted
        }
    }
    private func barcodes() -> [String: KnownBarcode] {
        let f: DiskFile<[String: KnownBarcode]> = file("barcodes")
        return closed ? [:] : f.loadOrDiscard()?.value ?? [:]
    }
    private func remember(_ foods: [Food], as scanned: String? = nil) {
        let coded = foods.compactMap { f in (scanned ?? Barcode.normalized(f.barcode)).map { (Barcode.key($0), f) } }
        guard !closed, !coded.isEmpty else { return }
        var all = barcodes()
        let now = clock.now()
        for (key, f) in coded { all[key] = KnownBarcode(food: f, at: now) }
        if all.count > Self.keptBarcodes {
            for (key, _) in all.sorted(by: { $0.value.at < $1.value.at }).prefix(all.count - Self.keptBarcodes) { all[key] = nil }
        }
        try? file("barcodes").save(all, at: now)
    }
    private func forget(food id: String) {
        guard !closed else { return }
        let all = barcodes(), rest = all.filter { $0.value.food.id != id }
        if rest.count < all.count { try? file("barcodes").save(rest, at: clock.now()) }
        if let r = recentFoods()?.value, r.contains(where: { $0.id == id }) {
            try? file("recent-foods").save(r.filter { $0.id != id }, at: clock.now())
            emit(.recentFoods)
        }
    }
    /// An own food: changes its values from now on, what is already in the diary stays. Needs the network.
    public func updateFood(id: String, _ draft: FoodDraft) async throws -> Food {
        let saved = try await api.updateFood(id: id, draft)
        forget(food: id)
        remember([saved.food])
        return saved.food
    }
    /// Needs the network. What is already in the diary stays.
    public func deleteFood(id: String) async throws {
        try await api.deleteFood(id: id)
        forget(food: id)
    }

    // MARK: Life of the store

    /// Every call gives a stream of its own.
    public func changes() -> AsyncStream<StoreChange> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: StoreChange.self, bufferingPolicy: .bufferingNewest(100))
        if closed { continuation.finish(); return stream }
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.forget(id) } }
        return stream
    }
    private func forget(_ id: UUID) { listeners[id] = nil }
    private func emit(_ change: StoreChange) {
        guard !closed else { return }
        for l in listeners.values { l.yield(change) }
        if change == .day(clock.today), let snapshots, (try? snapshots.save(snapshot())) != nil { for l in listeners.values { l.yield(.snapshot) } }
    }
    private func checkOpen() throws { if closed { throw StoreError.closed } }

    // MARK: Apple Health

    /// Brings Health in line with the diary: new, changed and deleted entries since `start` (the day the person switched it on), and what was
    /// written before it, in an earlier time of the switch. Call it after a change, after `sync` and when the app opens; without changes it does
    /// nothing. Entries wait for no network, days never loaded are left alone. An error stops it, and the next call does the rest.
    public func updateHealth(with writer: HealthWriter, since start: DiaryDate) async throws { try await healthTurn(writer, since: start) }
    /// Takes everything the app has written out of Health, weights included, and forgets what it has written. Without an open diary:
    /// `NutriSession.removeFromHealth`.
    public func removeFromHealth(with writer: HealthWriter) async throws { try await healthTurn(writer, since: nil) }

    /// What is in Health already.
    static func healthLedger(in folder: URL) -> DiskFile<HealthLedger> { DiskFile(folder.appendingPathComponent("health.json")) }

    /// One at a time: two at once would write the same entries twice.
    private func healthTurn(_ writer: HealthWriter, since start: DiaryDate?) async throws {
        let before = healthRun
        let run = Task {
            _ = await before?.result
            try Task.checkCancellation()
            try await self.writeHealth(writer, since: start)
        }
        healthRun = run
        try await withTaskCancellationHandler { try await run.value } onCancel: { run.cancel() }
    }
    private func writeHealth(_ writer: HealthWriter, since start: DiaryDate?) async throws {
        try checkOpen()
        let ledgerFile = Self.healthLedger(in: folder)
        var ledger = ledgerFile.loadOrDiscard()?.value ?? HealthLedger()
        guard let start else {
            try await writer.deleteEverything(knowsOfMeals: !ledger.records.isEmpty)
            return ledgerFile.remove()
        }
        let today = clock.today, first = max(start, today.adding(days: 1 - Self.keptDays))
        let dates = Set(first <= today ? (0...today.days(since: first)).map { first.adding(days: $0) } : [])
            .union(ledger.records.values.map(\.date).filter { $0 <= today })
        let loaded = dates.sorted().map { day($0) }.filter { $0.loadedAt != nil }
        let plan = HealthPlan(days: loaded.map(\.day), ledger: ledger, since: start, timeZone: clock.timeZone, now: clock.now())
        guard !plan.isEmpty else { return }
        // What has been done before an error counts too.
        defer { if !closed { try? ledgerFile.save(ledger, at: clock.now()) } }
        try await plan.carryOut(with: writer, updating: &ledger)
    }

    /// After this nothing is read or written any more, also not by requests still on their way: an erased diary cannot come back.
    func close() {
        closed = true
        days = [:]
        for l in listeners.values { l.finish() }
        listeners = [:]
    }
}
