import Foundation
import Testing
@testable import NutriKit

@Suite struct QueueTests {
    let now = moment("2026-12-10T11:40:00.000Z")
    func entry(_ grams: Double = 200) -> NewEntry { .food(quark, grams: grams, date: day("2026-12-10"), meal: .breakfast) }

    @Test func addedAndDeletedBeforeSendingIsNothing() {
        var q = PendingQueue()
        let e = entry()
        q.enqueue(.addEntry(e), at: now)
        q.enqueue(.addEntry(e), at: now)
        #expect(q.operations.count == 1, "a double tap adds once")
        q.enqueue(.updateEntry(base: e.entry, change: EntryChange(grams: 100)), at: now)
        #expect(q.operations.count == 1, "the edit went into the new entry")
        q.enqueue(.deleteEntry(e.entry), at: now)
        #expect(q.isEmpty)
        q.enqueue(.restoreEntry(e.entry), at: now)
        guard case .addEntry(let back)? = q.operations.first?.operation else { Issue.record("the entry must come back"); return }
        #expect(q.operations.count == 1 && back.grams == 100)
    }

    @Test func editsMerge() {
        var q = PendingQueue()
        let e = entry().entry
        q.enqueue(.updateEntry(base: e, change: EntryChange(grams: 100)), at: now)
        q.enqueue(.updateEntry(base: e, change: EntryChange(meal: .dinner)), at: now)
        q.enqueue(.updateEntry(base: e, change: EntryChange(grams: 150, note: .set("x"))), at: now)
        guard case .updateEntry(_, let c)? = q.operations.first?.operation else { Issue.record("no edit"); return }
        #expect(q.operations.count == 1 && c == EntryChange(grams: 150, meal: .dinner, note: .set("x")))
        q.enqueue(.deleteEntry(e), at: now)
        #expect(q.operations.count == 1)
        guard case .deleteEntry? = q.operations.first?.operation else { Issue.record("only the deletion is left"); return }
        q.enqueue(.restoreEntry(e), at: now)
        guard case .updateEntry? = q.operations.first?.operation else { Issue.record("undo brings the edit back"); return }
        #expect(q.operations.count == 1)
    }

    @Test func whatMayBeSentIsFrozen() {
        var q = PendingQueue()
        let e = entry()
        q.enqueue(.addEntry(e), at: now)
        q.willSend(q.operations[0].id)
        q.enqueue(.updateEntry(base: e.entry, change: EntryChange(grams: 100)), at: now)
        #expect(q.operations.count == 2, "a repeated add with other grams would change nothing on the server")
        q.enqueue(.deleteEntry(e.entry), at: now)
        #expect(q.operations.count == 2)
        guard case .deleteEntry? = q.operations.last?.operation else { Issue.record("the deletion must follow"); return }
    }

    @Test func weightKeepsTheLastWord() {
        var q = PendingQueue()
        let d = day("2026-12-10")
        q.enqueue(.logWeight(date: d, kg: 64), at: now)
        q.enqueue(.logWeight(date: d.adding(days: -1), kg: 65), at: now)
        q.enqueue(.logWeight(date: d, kg: 64.4), at: now)
        #expect(q.operations.count == 2 && q.pendingWeights == [d: .set(64.4), d.adding(days: -1): .set(65)])
        q.enqueue(.deleteWeight(date: d), at: now)
        #expect(q.pendingWeights[d] == .clear && q.operations.count == 2)
    }

    @Test func survivesTheDisk() throws {
        var q = PendingQueue()
        let e = entry()
        q.enqueue(.addEntry(e), at: now)
        q.enqueue(.createFood(id: "f1", draft: FoodDraft(name: "Сыр", per100: Nutrients(kcal: 350))), at: now)
        q.enqueue(.logWeight(date: day("2026-12-10"), kg: 64.4), at: now)
        q.enqueue(.deleteWeight(date: day("2026-12-09")), at: now)
        q.enqueue(.updateEntry(base: quickEntry, change: EntryChange(kcal: 100, fat: .clear)), at: now)
        q.enqueue(.deleteEntry(quickEntry), at: now)
        q.enqueue(.restoreEntry(quickEntry), at: now)
        #expect(try JSONDecoder().decode(PendingQueue.self, from: JSONEncoder().encode(q)) == q)
    }
    var quickEntry: DiaryEntry { NewEntry.quick(name: "Кофе", kcal: 60, date: day("2026-12-10"), meal: .snack, id: "q1").entry }

    @Test func refusedFoodTakesItsEntriesAlong() {
        var q = PendingQueue()
        var food = quark
        food.id = "new-food"
        let e = NewEntry.food(food, grams: 50, date: day("2026-12-10"), meal: .lunch, id: "e1")
        q.enqueue(.createFood(id: food.id, draft: FoodDraft(name: "Сыр")), at: now)
        q.enqueue(.addEntry(e), at: now)
        q.enqueue(.addEntry(entry()), at: now)
        q.wasRejected(q.operations[0].id, APIError(status: 409, code: .idTaken), at: now)
        #expect(q.operations.count == 1 && q.rejected.count == 1 && q.rejected[0].dependents.count == 1)
        q.retry(q.rejected[0].id, at: now)
        #expect(q.rejected.isEmpty && q.operations.count == 3)
        guard case .createFood(let fresh, _) = q.operations[1].operation, case .addEntry(let moved) = q.operations[2].operation else {
            Issue.record("wrong order"); return
        }
        #expect(fresh != "new-food" && moved.foodID == fresh, "a taken id is replaced everywhere")
    }

    @Test func overlayFollowsTheServerRules() throws {
        let d = try decode(DiaryDay.self, "day")
        #expect(d.applying([]) == d)
        let soupEntry = NewEntry.food(soup, grams: 300, date: d.date, meal: .dinner)
        var shown = d.applying([.addEntry(soupEntry)])
        #expect(shown.totals.kcal == 687 && shown.remaining?.kcal == 1213 && shown.mealCalories[.dinner] == 135)
        #expect(shown.incomplete.contains(.fat), "the soup does not know its fat")
        #expect(shown.applying([.addEntry(soupEntry)]).entries.count == 3, "already there: not twice")

        shown = d.applying([.updateEntry(base: d.entries[0], change: EntryChange(grams: 100))])
        #expect(shown.entries[0].nutrients.kcal == 121 && shown.entries[0].nutrients.protein == 17 && shown.totals.kcal == 431)

        let tomorrow = d.date.adding(days: 1)
        let move = DiaryOperation.updateEntry(base: d.entries[0], change: EntryChange(date: tomorrow))
        #expect(d.applying([move]).entries.count == 1)
        let next = DiaryDay(date: tomorrow, today: d.date).applying([move])
        #expect(next.entries.count == 1 && next.totals.kcal == 242)

        shown = d.applying([.deleteEntry(d.entries[0]), .deleteEntry(d.entries[1])])
        #expect(shown.totals.kcal == 0 && shown.incomplete.isEmpty && shown.remaining?.kcal == 1900)
        #expect(shown.exercises == d.exercises && shown.burnedCalories == 180)
    }
}

@Suite struct StoreTests {
    @Test func offlineDayThenSync() async throws {
        let phone = Phone(), store = try phone.store()
        await phone.server.set(offline: true)
        #expect(await store.day().loadedAt == nil, "never loaded: not the same as nothing eaten")
        let e = phone.quarkEntry()
        try await store.add([e])
        var shown = await store.day()
        #expect(shown.day.totals.kcal == 242 && shown.pendingEntryIDs == [e.id])
        #expect(await store.sync() == .offline)

        // The app is closed and opened again without a network.
        let again = try phone.store()
        #expect(await again.day().day.entries.map(\.id) == [e.id])
        #expect(await again.pendingCount == 1)
        await phone.server.set(offline: false)
        #expect(await again.sync() == .done)
        shown = await again.day()
        #expect(shown.pendingEntryIDs.isEmpty && shown.day.totals.kcal == 242 && shown.loadedAt != nil && shown.day.goals?.kcal == 2000)
        #expect(await phone.server.live("2026-12-10").count == 1)
    }

    @Test func lostAnswerAddsOnce() async throws {
        let phone = Phone(), store = try phone.store()
        let e = phone.quarkEntry()
        try await store.add([e])
        await phone.server.set(faults: [.lostAnswer])
        guard case .postponed(let error) = await store.sync() else { Issue.record("must wait"); return }
        #expect(error.code == .noAnswer)
        // The person edits it before the next try.
        try await store.update(await store.day().day.entries[0], EntryChange(grams: 100))
        #expect(await store.sync() == .done)
        #expect(await phone.server.live("2026-12-10").count == 1)
        #expect(await phone.server.grams(e.id) == 100)
        #expect(await store.day().day.totals.kcal == 121)
    }

    @Test func breakInTheMiddleKeepsTheOrder() async throws {
        let phone = Phone(), store = try phone.store()
        let entries = [phone.quarkEntry(100), phone.quarkEntry(200), phone.quarkEntry(300)]
        try await store.add(entries)
        await phone.server.set(onRequest: { [server = phone.server] line in
            if await server.log.count == 2 { await server.set(offline: true) }
        })
        #expect(await store.sync() == .offline)
        #expect(await store.pendingCount == 2)
        #expect(await phone.server.live("2026-12-10").count == 1)
        #expect(await store.day().day.totals.kcal == 726)
        await phone.server.set(onRequest: nil)
        await phone.server.set(offline: false)
        // A crash here: another store reads the queue from the disk.
        let again = try phone.store()
        #expect(await again.sync() == .done)
        #expect(await phone.server.order == entries.map(\.id))
    }

    @Test func refusedChangeIsShownAndDoesNotBlock() async throws {
        let phone = Phone(), store = try phone.store()
        let bad = phone.quarkEntry(100), good = phone.quarkEntry(200)
        try await store.add([bad, good])
        await phone.server.set(faults: [.status(400, "validation")])
        #expect(await store.sync() == .done)
        let rejected = await store.rejected
        #expect(rejected.count == 1 && rejected[0].error.code == .validation && rejected[0].operation.operation.entryID == bad.id)
        #expect(await store.day().day.entries.map(\.id) == [good.id])
        try await store.retryRejected(rejected[0].id)
        #expect(await store.day().day.entries.count == 2)
        #expect(await store.sync() == .done)
        #expect(await phone.server.live("2026-12-10").count == 2)
    }

    @Test func takenIDIsReplacedSilently() async throws {
        let phone = Phone(), store = try phone.store()
        let food = try await store.createFood(FoodDraft(name: "Сыр", per100: Nutrients(kcal: 380)))
        try await store.add([.food(food, grams: 30, date: day("2026-12-10"), meal: .snack)])
        await phone.server.set(faults: [.status(409, "id_taken")])
        #expect(await store.sync() == .done)
        #expect(await store.rejected.isEmpty)
        let saved = try #require(await phone.server.foods.keys.first), entry = try #require(await phone.server.live("2026-12-10").first)
        #expect(saved != food.id)
        #expect(entry["food_id"] == .string(saved), "the entry follows the new id of its food")
        // Twice in a row is not a coincidence: the person is told.
        try await store.add([phone.quarkEntry()])
        await phone.server.set(faults: [.status(409, "id_taken"), .status(409, "id_taken")])
        #expect(await store.sync() == .done)
        let shown = await store.day()
        #expect(shown.rejected.count == 1 && shown.rejected[0].entry?.name == "Творог 5%" && shown.day.entries.count == 1)
    }

    /// The server removes a photo nobody has used for three days and answers 404 to the whole request that names it.
    @Test func aPhotoThatIsGoneDoesNotTakeTheEntryWithIt() async throws {
        let phone = Phone(), store = try phone.store()
        _ = try await store.refreshDay()
        let photo = "aaaaaaaa-0000-4000-8000-000000000001"
        let new = NewEntry.food(quark, grams: 200, date: day("2026-12-10"), meal: .breakfast, photoID: photo)
        try await store.add([new])
        await phone.server.set(faults: [.status(404, "not_found")])
        #expect(await store.sync() == .done)
        var saved = try #require(await phone.server.live("2026-12-10").first)
        #expect(saved["id"] == .string(new.id) && saved["photo_id"] == nil, "the same entry, without the photo")
        #expect(await store.day().day.entries.map(\.photoID) == [nil])

        // An edit: what else was changed is saved.
        let entry = try #require(await store.day().day.entries.first)
        try await store.update(entry, EntryChange(grams: 100, photoID: .set(photo)))
        await phone.server.set(faults: [.status(404, "not_found")])
        #expect(await store.sync() == .done)
        saved = try #require(await phone.server.live("2026-12-10").first)
        #expect(saved["grams"] == .number(100) && saved["photo_id"] == nil)
        #expect(await store.rejected.isEmpty)

        // Only the photo: nothing is left to send, and the person is told.
        try await store.update(entry, EntryChange(photoID: .set(photo)))
        await phone.server.set(faults: [.status(404, "not_found")])
        #expect(await store.sync() == .done)
        #expect(await store.rejected.count == 1)
        #expect(await store.day().day.entries.count == 1)

        // It was the food, not the photo: once more and no further.
        await phone.server.clearLog()
        try await store.add([.food(quark, grams: 50, date: day("2026-12-10"), meal: .snack, photoID: photo)])
        await phone.server.set(faults: [.status(404, "not_found"), .status(404, "not_found")])
        #expect(await store.sync() == .done)
        #expect(await phone.server.log.count == 2)
        #expect(await store.rejected.count == 2)
        #expect(await store.rejected.last?.entry?.photoID == photo, "the person gets back what was logged, with the photo")
        // "Retry" when the photo was the reason after all.
        let id = try #require(await store.rejected.last?.id)
        try await store.retryRejected(id)
        await phone.server.set(faults: [.status(404, "not_found")])
        #expect(await store.sync() == .done)
        #expect(await store.rejected.count == 1)
        #expect(await phone.server.live("2026-12-10").count == 2)
    }

    @Test func theSameEntryTwiceIsLoggedOnce() async throws {
        let phone = Phone(), store = try phone.store(), entry = phone.quarkEntry()
        _ = try await store.refreshDay()
        try await store.add([entry])
        try await store.add([entry])
        #expect(await store.pendingCount == 1)
        #expect(await store.sync() == .done)
        // The second press comes when the first one has been sent already.
        try await store.add([entry])
        #expect(await store.day().day.entries.count == 1)
        #expect(await store.sync() == .done)
        #expect(await store.day().day.entries.count == 1)
        #expect(await phone.server.live("2026-12-10").count == 1)
    }

    @Test func sessionAndConsentKeepTheQueue() async throws {
        let phone = Phone(), store = try phone.store()
        try await store.add([phone.quarkEntry()])
        await phone.server.set(faults: [.status(401, "unauthorized"), .status(403, "consent_required"), .status(429, "rate_limited"), .html(200), .status(503, "x")])
        #expect(await store.sync() == .signInRequired)
        #expect(await store.sync() == .consentRequired)
        for _ in 0..<3 { if case .postponed = await store.sync() {} else { Issue.record("must wait") } }
        #expect(await store.pendingCount == 1)
        #expect(await store.rejected.isEmpty)
        #expect(await store.sync() == .done)
    }

    @Test func aServerErrorOnOneChangeDoesNotBlockForever() async throws {
        let phone = Phone(), store = try phone.store()
        try await store.add([phone.quarkEntry(100), phone.quarkEntry(200)])
        for _ in 0..<5 {
            await phone.server.set(faults: [.status(500, "internal")])
            if case .postponed = await store.sync() {} else { Issue.record("a short trouble is waited out") }
        }
        phone.clock.advance(3700)
        await phone.server.set(faults: [.status(500, "internal")])
        #expect(await store.sync() == .done)
        #expect(await store.rejected.count == 1)
        #expect(await phone.server.live("2026-12-10").count == 1)
    }

    @Test func deletedElsewhere() async throws {
        let phone = Phone(), store = try phone.store()
        let e = phone.quarkEntry()
        try await store.add([e])
        await store.sync()
        let shown = await store.day().day.entries[0]
        await phone.server.delete(e.id)
        try await store.delete(shown)
        #expect(await store.sync() == .done)
        #expect(await store.rejected.isEmpty, "already gone is what was wanted")
        try await store.restore(shown)
        await phone.server.set(faults: [.lostAnswer])
        await store.sync()
        #expect(await store.sync() == .done)
        #expect(await store.rejected.isEmpty, "the first try had worked")
        #expect(await phone.server.live("2026-12-10").count == 1)
    }

    @Test func movedEntryLeavesTheOldDay() async throws {
        let phone = Phone(), store = try phone.store()
        try await store.add([phone.quarkEntry()])
        await store.sync()
        try await store.refreshDay(day("2026-12-09"))
        try await store.update(await store.day().day.entries[0], EntryChange(date: day("2026-12-09")))
        #expect(await store.day().day.entries.isEmpty)
        #expect(await store.day(day("2026-12-09")).day.entries.count == 1)
        await store.sync()
        await phone.server.set(offline: true)
        #expect(await store.day().day.entries.isEmpty)
        #expect(await store.day(day("2026-12-09")).day.entries.count == 1)
    }

    @Test func lateAnswerDoesNotBringTheOldDayBack() async throws {
        let phone = Phone(), store = try phone.store()
        try await store.refreshDay()
        try await store.add([phone.quarkEntry()])
        // The change goes through while the answer to the refresh is on its way.
        let once = Once()
        await phone.server.set(onAnswer: { line in
            if line == "GET /diary", await once.first() { _ = await store.sync() }
        })
        try await store.refreshDay()
        #expect(await store.day().day.entries.count == 1)
    }
    actor Once { var done = false; func first() -> Bool { defer { done = true }; return !done } }

    @Test func dayChangesAtMidnight() async throws {
        let phone = Phone(), store = try phone.store()
        try await store.add([phone.quarkEntry()])
        await store.sync()
        phone.clock.now = moment("2026-12-10T22:30:00.000Z") // 00:30 in Vilnius
        await phone.server.set(offline: true)
        #expect(await store.today == day("2026-12-11"))
        let new = await store.day()
        #expect(new.day.date == day("2026-12-11") && new.day.entries.isEmpty && new.day.goals?.kcal == 2000 && new.loadedAt == nil)
        let old = await store.day(day("2026-12-10"))
        #expect(old.day.today == day("2026-12-11") && old.day.advice(hour: 0) == .pastDay)
    }

    @Test func damagedFiles() async throws {
        let phone = Phone(), store = try phone.store()
        try await store.add([phone.quarkEntry()])
        await store.sync()
        try await store.add([phone.quarkEntry(50)])
        try await store.add([phone.quarkEntry(60)])
        let files = phone.folder
        // The write of the queue was cut off in the middle, and a day's file is garbage.
        let queue = files.appendingPathComponent("queue.json")
        try Data(contentsOf: queue).prefix(100).write(to: queue)
        try Data("{\"format\":1,\"savedAt\"".utf8).write(to: files.appendingPathComponent("days/2026-12-10.json"))
        let again = try phone.store()
        #expect(again.recoveredQueue)
        #expect(await again.pendingCount == 1, "the copy before the last change is used")
        #expect(FileManager.default.fileExists(atPath: files.appendingPathComponent("queue-damaged.json").path))
        #expect(await again.day().loadedAt == nil, "a broken day counts as not loaded")
        await again.sync()
        #expect(await again.day().day.entries.count == 2)
    }

    @Test func filesOfAnotherFormatAreNotRead() async throws {
        let phone = Phone()
        let f = DiskFile<[String]>(phone.root.appendingPathComponent("x.json"))
        try f.save(["a"], at: phone.clock.now)
        #expect(try f.load()?.value == ["a"])
        try Data(String(decoding: Data(contentsOf: f.url), as: UTF8.self).replacingOccurrences(of: "\"format\":1", with: "\"format\":2").utf8).write(to: f.url)
        #expect(throws: DiskFile<[String]>.Damaged.self) { _ = try f.load() }
        #expect(f.loadOrDiscard() == nil && !FileManager.default.fileExists(atPath: f.url.path))
    }

    @Test func oldDaysGoButNotTheOneOnTheScreen() async throws {
        let phone = Phone(), store = try phone.store()
        for i in 0..<(DiaryStore.keptDays + 5) { try await store.refreshDay(day("2026-12-10").adding(days: -i)) }
        let seen = try await store.refreshDay(day("2020-01-01"))
        #expect(seen.loadedAt != nil)
        let count = try FileManager.default.contentsOfDirectory(atPath: phone.folder.appendingPathComponent("days").path).count
        #expect(count == DiaryStore.keptDays)
    }

    @Test func ownFoodOffline() async throws {
        let phone = Phone(), store = try phone.store()
        await phone.server.set(offline: true)
        let cheese = try await store.createFood(FoodDraft(name: "Сыр", brand: "Džiugas", barcode: "4770000000048", per100: Nutrients(kcal: 380, protein: 30)))
        try await store.add([.food(cheese, grams: 30, date: day("2026-12-10"), meal: .snack)])
        #expect(await store.day().day.totals.kcal == 114)
        #expect(try await store.food(barcode: "4770000000048")?.id == cheese.id, "known on this phone")
        #expect(await store.knownFoods(matching: "dziugas").count == 1)
        await #expect(throws: APIError.self) { _ = try await store.food(barcode: "4770000000055") }
        await phone.server.set(offline: false)
        #expect(await store.sync() == .done)
        #expect(await phone.server.log.filter { $0.hasPrefix("POST") }.suffix(2) == ["POST /foods", "POST /diary/entries"])
    }

    @Test func weights() async throws {
        let phone = Phone(), store = try phone.store()
        try await store.logWeight(64)
        try await store.logWeight(64.4)
        #expect(await store.sync() == .done)
        #expect(await phone.server.weights == ["2026-12-10": 64.4])
        #expect(await phone.server.log.filter { $0 == "POST /weights" }.count == 1)
    }

    @Test func changesAreAnnounced() async throws {
        let phone = Phone(), snapshots = SnapshotStore(folder: phone.root), store = try phone.store(snapshots: snapshots)
        var changes = await store.changes().makeAsyncIterator()
        try await store.add([phone.quarkEntry()])
        #expect(await changes.next() == .day(day("2026-12-10")))
        #expect(await changes.next() == .snapshot)
        #expect(await changes.next() == .queue)
        #expect(snapshots.load()?.eatenKcal == 242 && snapshots.load()?.hasServerData == false)
        await store.close()
        #expect(await changes.next() == nil)
        await #expect(throws: StoreError.closed) { try await store.add([phone.quarkEntry()]) }
    }

    @Test func snapshotAndMidnight() throws {
        let d = try decode(DiaryDay.self, "day")
        let s = DiarySnapshot(d, hasServerData: true, timeZoneID: "Europe/Vilnius", updatedAt: moment("2026-12-10T11:40:00.000Z"))
        #expect(s.remainingKcal == 1348 && !s.isIncomplete && s.fraction == 552.0 / 1900)
        #expect(s.scale.parts.map(\.meal) == [.breakfast, .lunch, .dinner, .snack] && s.scale.parts.map(\.kcal) == [242, 310, 0, 0])
        #expect(s.scale.aiKcal == 310 && s.scale.aiSpans == [.init(from: 242, to: 552)])
        #expect(DiarySnapshot.content(s, at: moment("2026-12-10T21:59:59.000Z")) == .today(s))
        #expect(DiarySnapshot.content(s, at: moment("2026-12-10T22:00:00.000Z")) == .newDay(goalKcal: 1900))
        #expect(DiarySnapshot.content(s, at: moment("2026-12-09T12:00:00.000Z")) == .newDay(goalKcal: 1900), "the clock was set back")
        #expect(DiarySnapshot.content(nil, at: Date()) == .none)
        #expect(DiarySnapshot.nextChange(s, after: moment("2026-12-10T11:40:00.000Z")) == moment("2026-12-10T22:00:00.000Z"))
        #expect(try JSONDecoder().decode(DiarySnapshot.self, from: JSONEncoder().encode(s)) == s)

        // Each sum says for itself whether it is complete; a file written before this field is still read.
        var partial = d
        partial.entries.append(NewEntry.food(soup, grams: 100, date: d.date, meal: .dinner).entry)
        partial.recalculate()
        let p = DiarySnapshot(partial, hasServerData: true, timeZoneID: "Europe/Vilnius", updatedAt: Date())
        #expect(!p.isPartial(.kcal) && p.isPartial(.protein) && p.isPartial(.fat) && p.isPartial(.carbs) && p.incomplete == [.protein, .fat, .carbs])
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as? [String: Any])
        old["incomplete"] = nil
        let read = try JSONDecoder().decode(DiarySnapshot.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(read.incomplete == nil && !read.isPartial(.protein) && read.eatenKcal == p.eatenKcal)
    }
}

@Suite struct ScaleTests {
    func entry(_ kcal: Double?, _ meal: Meal, ai: Bool = false) -> DiaryEntry {
        DiaryEntry(id: LocalID.make(), date: day("2026-12-10"), meal: meal, name: "x", amount: 1, unit: "serving", grams: nil,
                   nutrients: Nutrients(kcal: kcal), loggedBy: ai ? "Claude" : nil)
    }
    @Test func spansOfTheAI() {
        // Entries come by time, the scale goes by meals.
        let s = DayScale([entry(100, .lunch, ai: true), entry(200, .breakfast), entry(50, .breakfast, ai: true), entry(30, .lunch, ai: true),
                          entry(70, .lunch), entry(90, .snack, ai: true), entry(nil, .dinner, ai: true)])
        #expect(s.parts.map(\.kcal) == [250, 200, nil, 90])
        #expect(s.parts.map(\.isIncomplete) == [false, false, true, false])
        #expect(s.aiSpans == [.init(from: 200, to: 380), .init(from: 450, to: 540)] && s.aiKcal == 270)
        #expect(DayScale([]).aiKcal == 0 && DayScale([entry(nil, .lunch, ai: true)]).aiKcal == nil)
    }
    @Test func nothingKnownMeansNoRemainder() {
        let d = DiaryDay(date: day("2026-12-10"), today: day("2026-12-10"), entries: [entry(nil, .lunch)], goals: Goals(kcal: 2000))
        let s = DiarySnapshot(d, hasServerData: true, timeZoneID: "Europe/Vilnius", updatedAt: Date())
        #expect(s.eatenKcal == nil && s.remainingKcal == nil && s.isIncomplete && s.fraction == nil && s.goalKcal == 2000)
    }
}

@Suite struct SessionTests {
    @Test func opensOfflineFromThePhone() async throws {
        let phone = Phone()
        #expect(try await phone.session().restore().me != nil)
        await phone.server.set(offline: true)
        let s = try phone.session()
        #expect(try await s.restore().me?.user.id == phone.userID)
        #expect((await s.store) != nil)
    }

    @Test func expiredSessionKeepsTheDiary() async throws {
        let phone = Phone(), tokens = MemoryTokenStore("ntr_st_test"), s = try phone.session(tokens: tokens)
        try await s.restore()
        let store = try #require(await s.store)
        await phone.server.set(offline: true)
        try await store.add([phone.quarkEntry()])
        await phone.server.set(offline: false)
        await phone.server.set(token: "ntr_st_second", user: phone.userID)
        #expect(await store.sync() == .signInRequired)
        #expect(await s.state == .expired)
        #expect(await tokens.token() == nil)
        #expect(await s.unsentChanges == 1)
        // The app starts again: still "expired", not a clean "signed out".
        #expect(try await phone.session(tokens: tokens).restore() == .expired)
        await tokens.setToken("ntr_st_second")
        #expect(try await s.refreshProfile().me != nil)
        #expect(await s.store?.sync() == .done)
        #expect(await phone.server.live("2026-12-10").count == 1)
    }

    @Test func oldRefusalDoesNotEndTheNewSession() async throws {
        let phone = Phone(), tokens = MemoryTokenStore("ntr_st_test"), s = try phone.session(tokens: tokens)
        try await s.restore()
        await phone.server.set(token: "ntr_st_second", user: phone.userID)
        await phone.server.set(onRequest: { line in if line == "GET /foods/recent" { await tokens.setToken("ntr_st_second") } })
        _ = try? await s.api.recentFoods()
        #expect(await s.state.me != nil)
        #expect(await tokens.token() == "ntr_st_second")
    }

    @Test func consentClosesTheDiary() async throws {
        let phone = Phone(), snapshots = SnapshotStore(folder: phone.root.appendingPathComponent("group")), s = try phone.session(snapshots: snapshots)
        try await s.restore()
        let store = try #require(await s.store)
        await phone.server.set(offline: true)
        try await store.add([phone.quarkEntry()])
        #expect(snapshots.load() != nil)
        await phone.server.set(offline: false)
        await phone.server.set(consentRequired: true)
        await store.sync()
        guard case .consentRequired = await s.state else { Issue.record("the consent screen must open"); return }
        #expect(await s.store == nil && snapshots.load() == nil)
        // Also after a restart without a network.
        await phone.server.set(offline: true)
        guard case .consentRequired = try await phone.session().restore() else { Issue.record("still closed"); return }
        await phone.server.set(offline: false)
        #expect(try await s.giveConsent(ConsentMarks(adult: true, terms: true, health: true)).me != nil)
        #expect(await s.store?.pendingCount == 1)
        #expect(await s.store?.sync() == .done)
    }

    /// Whoever hears that the consent is needed reads the widgets again: by then the snapshot must be gone.
    @Test func snapshotIsGoneBeforeTheConsentIsAskedFor() async throws {
        let phone = Phone(), snapshots = SnapshotStore(folder: phone.root.appendingPathComponent("group")), s = try phone.session(snapshots: snapshots)
        try await s.restore()
        _ = try await s.store?.refreshDay()
        #expect(snapshots.load() != nil)
        let heard = Task {
            for await state in await s.states() { if case .consentRequired = state { return snapshots.load() == nil } }
            return false
        }
        await phone.server.set(consentRequired: true)
        _ = try? await s.store?.refreshDay()
        #expect(await heard.value)
    }

    @Test func firstConsentTakesTheTimeZoneOfThePhone() async throws {
        let phone = Phone(), s = try phone.session(), marks = ConsentMarks(adult: true, terms: true, health: true)
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo")), lisbon = try #require(TimeZone(identifier: "Europe/Lisbon"))
        await phone.server.set(consentRequired: true)
        guard case .consentRequired(let me) = try await s.restore() else { Issue.record("the consent screen must open"); return }
        #expect(me.consentReason == .firstTime)
        #expect(try await s.giveConsent(marks, language: .lt, timeZone: tokyo).me?.user.timeZoneID == "Asia/Tokyo")
        #expect(await phone.server.text(ofProfile: "locale") == "lt")
        #expect(await s.store?.day().day.timeZoneID == "Asia/Tokyo")
        // The terms have changed while the person is travelling: the zone is theirs already.
        await phone.server.set(consentRequired: true)
        guard case .consentRequired(let again) = try await s.refreshProfile() else { Issue.record("the consent screen must open"); return }
        #expect(again.consentReason == .textsChanged)
        #expect(try await s.giveConsent(marks, language: .lt, timeZone: lisbon).me?.user.timeZoneID == "Asia/Tokyo")
    }

    /// The person has stopped using Apple ID with nutri.
    @Test func endOfTheSessionKeepsWhatWasNotSent() async throws {
        let phone = Phone(), tokens = MemoryTokenStore("ntr_st_test"), s = try phone.session(tokens: tokens)
        try await s.restore()
        await phone.server.set(offline: true)
        try await s.store?.add([phone.quarkEntry()])
        #expect(await s.endSession() == .expired)
        #expect(await tokens.token() == nil)
        // Once more, as at the next start of the app: the change still waits.
        let next = try phone.session(tokens: tokens)
        #expect(try await next.restore() == .expired)
        #expect(await next.endSession() == .expired)
        await phone.server.set(offline: false)
        await tokens.setToken("ntr_st_test")
        try await next.refreshProfile()
        #expect(await next.store?.pendingCount == 1)
        // With a network it is sent first, and then nothing has to stay.
        #expect(await next.endSession() == .signedOut)
        #expect(await phone.server.live("2026-12-10").count == 1)
        #expect(try FileManager.default.contentsOfDirectory(atPath: phone.root.path).isEmpty)
    }

    @Test func signOutErasesEverything() async throws {
        let phone = Phone(), tokens = MemoryTokenStore("ntr_st_test"), snapshots = SnapshotStore(folder: phone.root.appendingPathComponent("group"))
        let s = try phone.session(tokens: tokens, snapshots: snapshots)
        try await s.restore()
        let store = try #require(await s.store)
        try await store.add([phone.quarkEntry()])
        // An answer that comes after the sign-out must not write anything.
        await phone.server.set(onRequest: { line in if line == "GET /diary" { await s.signOut() } })
        await #expect(throws: (any Error).self) { try await store.refreshDay() }
        #expect(await s.state == .signedOut)
        #expect(await tokens.token() == nil)
        #expect(await s.store == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: phone.root.path).isEmpty)
        #expect(try await phone.session(tokens: tokens).restore() == .signedOut)
    }

    @Test func lateProfileDoesNotOpenAfterSignOut() async throws {
        let phone = Phone(), s = try phone.session()
        try await s.restore()
        await phone.server.set(onRequest: { line in if line == "GET /me" { await s.signOut() } })
        await #expect(throws: CancellationError.self) { try await s.refreshProfile() }
        #expect(await s.state == .signedOut)
        #expect(try FileManager.default.contentsOfDirectory(atPath: phone.root.path).isEmpty)
    }

    @Test func accountDeletionNeedsTheServer() async throws {
        let phone = Phone(), s = try phone.session()
        try await s.restore()
        await phone.server.set(offline: true)
        await #expect(throws: APIError.self) { try await s.deleteAccount() }
        #expect(await s.store != nil, "nothing is erased until the server has confirmed")
        await phone.server.set(offline: false)
        try await s.deleteAccount()
        #expect(await s.state == .signedOut)
    }

    @Test func anotherAccountDoesNotSeeTheFirst() async throws {
        let phone = Phone(), tokens = MemoryTokenStore("ntr_st_test"), s = try phone.session(tokens: tokens)
        try await s.restore()
        try await s.store?.add([phone.quarkEntry()])
        let other = "22222222-2222-4222-8222-222222222222"
        await phone.server.set(token: "ntr_st_other", user: other)
        await tokens.setToken("ntr_st_other")
        try await s.refreshProfile()
        #expect(await s.store?.userID == other)
        #expect(await s.store?.day().day.entries.isEmpty == true)
        #expect(FileManager.default.fileExists(atPath: phone.folder.path), "unsent changes of the first account wait for it")
    }
}
