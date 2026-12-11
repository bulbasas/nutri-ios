import Foundation

/// What nutri has written to Health from this phone, so that only changes are written again. `DiaryStore.updateHealth` keeps it on disk.
public struct HealthLedger: Codable, Hashable, Sendable {
    struct Record: Codable, Hashable, Sendable {
        var date: DiaryDate
        var meal: Meal
        var sample: HealthFoodSample
    }
    var records: [String: Record] = [:]

    public init() {}
    public var entryIDs: Set<String> { Set(records.keys) }
}

/// The difference between the diary and what Health already has from nutri.
public struct HealthPlan: Hashable, Sendable {
    /// New and changed entries.
    public private(set) var save: [HealthFoodSample] = []
    /// Entries that are deleted, or whose calories are no longer known.
    public private(set) var delete: [String] = []
    private var records: [String: HealthLedger.Record] = [:]

    public var isEmpty: Bool { save.isEmpty && delete.isEmpty }

    /// - Parameters:
    ///   - days: only days that are really loaded; an entry that is missing in one of them counts as deleted. Days after today wait for their turn.
    ///   - start: entries of earlier days are not added; those that were written once are still corrected and deleted.
    public init(days: [DiaryDay], ledger: HealthLedger, since start: DiaryDate? = nil, timeZone: TimeZone, now: Date = Date()) {
        let today = DiaryDate(now, in: timeZone)
        let shown = days.filter { $0.date <= today }
        var seen = Set<String>()
        for entry in shown.flatMap(\.entries) where entry.nutrients.kcal != nil && seen.insert(entry.id).inserted {
            let old = ledger.records[entry.id]
            if let start, entry.date < start, old == nil { continue }
            var new = HealthFoodSample(entry, version: max(Int(now.timeIntervalSince1970), (old?.sample.version ?? 0) + 1), timeZone: timeZone, now: now)
            if let old {
                // The hour is only a guess: it moves with the day and the meal, not because time has passed.
                if old.date == entry.date, old.meal == entry.meal { new.moment = old.sample.moment }
                if old.sample.name == new.name, old.sample.moment == new.moment, old.sample.nutrients == new.nutrients { continue }
            }
            save.append(new)
            records[entry.id] = .init(date: entry.date, meal: entry.meal, sample: new)
        }
        let dates = Set(shown.map(\.date))
        delete = ledger.records.filter { dates.contains($0.value.date) && !seen.contains($0.key) }.keys.sorted()
    }
    /// The ledger follows every step that has succeeded: after an error the next plan does only the rest.
    public func carryOut(with writer: HealthWriter, updating ledger: inout HealthLedger) async throws {
        if !delete.isEmpty {
            try await writer.deleteMeals(delete)
            for id in delete { ledger.records[id] = nil }
        }
        if !save.isEmpty {
            try await writer.save(save)
            ledger.records.merge(records) { $1 }
        }
    }
}
