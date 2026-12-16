import Foundation

/// A change made on the phone that the server has to learn about.
public enum DiaryOperation: Hashable, Sendable {
    case addEntry(NewEntry)
    /// `base` is the entry as it looked before the edit.
    case updateEntry(base: DiaryEntry, change: EntryChange)
    case deleteEntry(DiaryEntry)
    case restoreEntry(DiaryEntry)
    case createFood(id: String, draft: FoodDraft)
    case logWeight(date: DiaryDate, kg: Double)
    case deleteWeight(date: DiaryDate)

    public var entryID: String? {
        switch self {
        case .addEntry(let e): e.id
        case .updateEntry(let e, _), .deleteEntry(let e), .restoreEntry(let e): e.id
        case .createFood, .logWeight, .deleteWeight: nil
        }
    }
    var weightDate: DiaryDate? {
        switch self {
        case .logWeight(let d, _), .deleteWeight(let d): d
        default: nil
        }
    }
    /// The days whose picture the change touches: two when an entry moves to another day.
    public var dates: Set<DiaryDate> {
        switch self {
        case .addEntry(let e): [e.date]
        case .updateEntry(let e, let c): [e.date, c.date ?? e.date]
        case .deleteEntry(let e), .restoreEntry(let e): [e.date]
        case .createFood, .logWeight, .deleteWeight: []
        }
    }
}

extension DiaryOperation: Codable {
    private enum Key: String, CodingKey { case type, new, entry, change, id, food, date, kg }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "add_entry": self = .addEntry(try c.decode(NewEntry.self, forKey: .new))
        case "update_entry": self = .updateEntry(base: try c.decode(DiaryEntry.self, forKey: .entry), change: try c.decode(EntryChange.self, forKey: .change))
        case "delete_entry": self = .deleteEntry(try c.decode(DiaryEntry.self, forKey: .entry))
        case "restore_entry": self = .restoreEntry(try c.decode(DiaryEntry.self, forKey: .entry))
        case "create_food": self = .createFood(id: try c.decode(String.self, forKey: .id), draft: try c.decode(FoodDraft.self, forKey: .food))
        case "log_weight": self = .logWeight(date: try c.decode(DiaryDate.self, forKey: .date), kg: try c.decode(Double.self, forKey: .kg))
        case "delete_weight": self = .deleteWeight(date: try c.decode(DiaryDate.self, forKey: .date))
        default: throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "unknown operation \(type)")
        }
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        switch self {
        case .addEntry(let e): try c.encode("add_entry", forKey: .type); try c.encode(e, forKey: .new)
        case .updateEntry(let e, let change):
            try c.encode("update_entry", forKey: .type); try c.encode(e, forKey: .entry); try c.encode(change, forKey: .change)
        case .deleteEntry(let e): try c.encode("delete_entry", forKey: .type); try c.encode(e, forKey: .entry)
        case .restoreEntry(let e): try c.encode("restore_entry", forKey: .type); try c.encode(e, forKey: .entry)
        case .createFood(let id, let draft): try c.encode("create_food", forKey: .type); try c.encode(id, forKey: .id); try c.encode(draft, forKey: .food)
        case .logWeight(let d, let kg): try c.encode("log_weight", forKey: .type); try c.encode(d, forKey: .date); try c.encode(kg, forKey: .kg)
        case .deleteWeight(let d): try c.encode("delete_weight", forKey: .type); try c.encode(d, forKey: .date)
        }
    }
}

public struct PendingOperation: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public internal(set) var operation: DiaryOperation
    public let createdAt: Date
    /// The request may have reached the server (it was sent and no clear "no" came back). From then on the operation is not changed any more:
    /// later edits go after it, because a repeated request with the same id changes nothing on the server.
    public internal(set) var maybeSent = false
    /// Answers "internal error" in a row, and when the first of them came.
    var serverErrors = 0
    var failingSince: Date?
    /// Its id was taken on the server and a new one was made.
    var hasNewID = false
    /// The photo it goes without now, because the server did not find something. When the server refuses it all the same, the photo comes back.
    var photoTakenOff: String?

    init(_ operation: DiaryOperation, at date: Date) { id = UUID(); self.operation = operation; createdAt = date }
}

/// A change the server has refused. It is not applied to the diary any more; the person decides: try again or drop it.
public struct RejectedOperation: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID { operation.id }
    public var operation: PendingOperation
    /// Changes that make sense only after it (edits of an entry that was not added, entries of a food that was not created).
    public var dependents: [PendingOperation]
    public var error: APIError
    public var rejectedAt: Date
    /// The entry as it would have looked; nil for a weight or a food.
    public var entry: DiaryEntry? {
        switch operation.operation {
        case .addEntry(let e): e.entry
        case .updateEntry(let e, let change): change.applied(to: e)
        case .deleteEntry(let e), .restoreEntry(let e): e
        case .createFood, .logWeight, .deleteWeight: nil
        }
    }
}

/// Unsent changes in the order they were made. A plain value: every rule is here, the network is in DiaryStore.
public struct PendingQueue: Codable, Hashable, Sendable {
    public private(set) var operations: [PendingOperation] = []
    public private(set) var rejected: [RejectedOperation] = []
    /// What deleting an entry took out of the queue, so that "Undo" can put it back.
    private var undo: [Undo] = []
    private struct Undo: Codable, Hashable { var entryID: String; var removed: [PendingOperation]; var serverKnowsDelete: Bool }

    public init() {}

    public var isEmpty: Bool { operations.isEmpty }
    /// Entries of the diary with a change on its way.
    public var pendingEntryIDs: Set<String> { Set(operations.compactMap(\.operation.entryID)) }
    /// Weights not yet on the server: `.set` a new one, `.clear` a deleted one.
    public var pendingWeights: [DiaryDate: FieldChange<Double>] {
        var w: [DiaryDate: FieldChange<Double>] = [:]
        for op in operations {
            switch op.operation {
            case .logWeight(let d, let kg): w[d] = .set(kg)
            case .deleteWeight(let d): w[d] = .clear
            default: break
            }
        }
        return w
    }

    // MARK: Adding a change

    mutating func enqueue(_ operation: DiaryOperation, at date: Date) {
        switch operation {
        case .addEntry(let e):
            guard !operations.contains(where: { if case .addEntry(let x) = $0.operation { x.id == e.id } else { false } }) else { return }
            operations.append(PendingOperation(operation, at: date))
        case .updateEntry(let base, let change): update(base, change, at: date)
        case .deleteEntry(let e): delete(e, at: date)
        case .restoreEntry(let e): restore(e, at: date)
        case .createFood: operations.append(PendingOperation(operation, at: date))
        case .logWeight(let d, _), .deleteWeight(let d):
            // Only the last word about a day counts.
            operations.removeAll { !$0.maybeSent && $0.operation.weightDate == d }
            operations.append(PendingOperation(operation, at: date))
        }
    }

    private func indices(of entryID: String) -> [Int] { operations.indices.filter { operations[$0].operation.entryID == entryID } }

    private mutating func update(_ base: DiaryEntry, _ change: EntryChange, at date: Date) {
        guard !change.isEmpty else { return }
        if let i = indices(of: base.id).last {
            switch operations[i].operation {
            case .deleteEntry: return
            case .addEntry(let e) where !operations[i].maybeSent:
                if let merged = e.absorbing(change) { operations[i].operation = .addEntry(merged); return }
            case .updateEntry(let first, let earlier) where !operations[i].maybeSent:
                if let merged = earlier.merged(with: change) { operations[i].operation = .updateEntry(base: first, change: merged); return }
            default: break
            }
        }
        operations.append(PendingOperation(.updateEntry(base: base, change: change), at: date))
    }

    private mutating func delete(_ entry: DiaryEntry, at date: Date) {
        let mine = indices(of: entry.id)
        if let last = mine.last, case .deleteEntry = operations[last].operation { return }
        let unsent = mine.filter { !operations[$0].maybeSent }.map { operations[$0] }
        operations.removeAll { op in unsent.contains { $0.id == op.id } }
        // Never added on the server, or still deleted there (the undo had not gone out yet): nothing to tell it.
        let nothingToSend = unsent.contains {
            switch $0.operation {
            case .addEntry, .restoreEntry: true
            default: false
            }
        }
        if !nothingToSend { operations.append(PendingOperation(.deleteEntry(entry), at: date)) }
        undo.removeAll { $0.entryID == entry.id }
        undo.append(Undo(entryID: entry.id, removed: unsent, serverKnowsDelete: !nothingToSend))
        if undo.count > 20 { undo.removeFirst(undo.count - 20) }
    }

    private mutating func restore(_ entry: DiaryEntry, at date: Date) {
        let mine = indices(of: entry.id)
        if let last = mine.last, case .restoreEntry = operations[last].operation { return }
        let record = undo.first { $0.entryID == entry.id }
        undo.removeAll { $0.entryID == entry.id }
        if let last = mine.last, case .deleteEntry = operations[last].operation, !operations[last].maybeSent {
            operations.remove(at: last)
        } else if record.map(\.serverKnowsDelete) ?? true {
            operations.append(PendingOperation(.restoreEntry(entry), at: date))
        }
        operations.append(contentsOf: record?.removed ?? [])
    }

    // MARK: Sending

    /// Before the request goes out: if the app dies now, the operation counts as possibly done.
    mutating func willSend(_ id: UUID) { if let i = index(id) { operations[i].maybeSent = true } }
    /// The request certainly did not reach the diary (no network, refused session).
    mutating func wasNotSent(_ id: UUID, before: Bool) { if let i = index(id) { operations[i].maybeSent = before } }
    mutating func succeeded(_ id: UUID) { if let i = index(id) { operations.remove(at: i) } }
    /// True when the server has failed on this very change again and again for an hour: it must not hold up everything behind it.
    /// A shorter trouble (the database restarts) is waited out.
    mutating func serverFailed(_ id: UUID, at date: Date) -> Bool {
        guard let i = index(id) else { return false }
        operations[i].serverErrors += 1
        let since = operations[i].failingSince ?? date
        operations[i].failingSince = since
        return operations[i].serverErrors >= 5 && date.timeIntervalSince(since) >= 3600
    }
    private func index(_ id: UUID) -> Int? { operations.firstIndex { $0.id == id } }

    mutating func wasRejected(_ id: UUID, _ error: APIError, at date: Date) {
        guard let i = index(id) else { return }
        var op = operations.remove(at: i)
        // The photo was not the reason: the person gets back what they have logged.
        if let photo = op.photoTakenOff {
            op.operation = op.operation.withPhoto(photo)
            op.photoTakenOff = nil
        }
        var dependents: [PendingOperation] = []
        switch op.operation {
        case .addEntry(let e):
            dependents = take { $0.operation.entryID == e.id }
            // The person has already deleted it: there is nothing to report.
            if let last = dependents.last, case .deleteEntry = last.operation { return }
        case .createFood(let food, _):
            let added = Set(operations.compactMap { op -> String? in
                if case .addEntry(let e) = op.operation, e.foodIDs.contains(food) { e.id } else { nil }
            })
            dependents = take { $0.operation.entryID.map(added.contains) ?? false }
        default: break
        }
        rejected.append(RejectedOperation(operation: op, dependents: dependents, error: error, rejectedAt: date))
    }
    private mutating func take(_ matches: (PendingOperation) -> Bool) -> [PendingOperation] {
        let t = operations.filter(matches)
        operations.removeAll(where: matches)
        return t
    }

    // MARK: Refused changes

    /// Puts a refused change and what depends on it back at the end of the queue.
    mutating func retry(_ id: UUID, at date: Date) {
        guard let i = rejected.firstIndex(where: { $0.id == id }) else { return }
        let r = rejected.remove(at: i)
        let ops = ([r.operation] + r.dependents).map { PendingOperation($0.operation, at: date) }
        operations.append(contentsOf: ops)
        if r.error.code == .idTaken { _ = takeNewID(ops[0].id) }
    }
    /// The id made on the phone belongs to something else on the server: the same change goes again with a new one, and so does everything
    /// that refers to it. Once by itself; false the second time, then the person decides.
    mutating func takeNewID(_ id: UUID) -> Bool {
        guard let i = index(id), !operations[i].hasNewID else { return false }
        let fresh = LocalID.make()
        switch operations[i].operation {
        case .addEntry(let e): for j in operations.indices { operations[j].operation = operations[j].operation.replacing(entryID: e.id, with: fresh) }
        case .createFood(let food, _): for j in operations.indices { operations[j].operation = operations[j].operation.replacing(foodID: food, with: fresh) }
        default: return false
        }
        operations[i].hasNewID = true
        operations[i].maybeSent = false
        return true
    }
    /// The server removes a photo that nothing was attached to for three days, and then refuses a change that names it: the change goes again
    /// without the photo. False when there is none, or nothing but the photo was to be changed.
    mutating func takeOffPhoto(_ id: UUID, wasMaybeSent before: Bool) -> Bool {
        guard let i = index(id) else { return false }
        switch operations[i].operation {
        case .addEntry(var e):
            guard let photo = e.photoID else { return false }
            e.photoID = nil
            operations[i].photoTakenOff = photo
            operations[i].operation = .addEntry(e)
        case .updateEntry(let base, var change):
            guard case .set(let photo) = change.photoID else { return false }
            change.photoID = .keep
            if change.isEmpty { return false }
            operations[i].photoTakenOff = photo
            operations[i].operation = .updateEntry(base: base, change: change)
        default: return false
        }
        operations[i].maybeSent = before
        return true
    }
    mutating func discard(_ id: UUID) { rejected.removeAll { $0.id == id } }
}

private extension DiaryOperation {
    /// With the photo it had, unless another one has been chosen since.
    func withPhoto(_ id: String) -> DiaryOperation {
        switch self {
        case .addEntry(var e) where e.photoID == nil:
            e.photoID = id
            return .addEntry(e)
        case .updateEntry(let base, var change) where change.photoID == .keep:
            change.photoID = .set(id)
            return .updateEntry(base: base, change: change)
        default: return self
        }
    }
    func replacing(entryID old: String, with new: String) -> DiaryOperation {
        func renamed(_ e: DiaryEntry) -> DiaryEntry { var e = e; if e.id == old { e.id = new }; return e }
        return switch self {
        case .addEntry(let e): .addEntry(e.id == old ? e.withID(new) : e)
        case .updateEntry(let e, let c): .updateEntry(base: renamed(e), change: c)
        case .deleteEntry(let e): .deleteEntry(renamed(e))
        case .restoreEntry(let e): .restoreEntry(renamed(e))
        default: self
        }
    }
    func replacing(foodID old: String, with new: String) -> DiaryOperation {
        func renamed(_ e: DiaryEntry) -> DiaryEntry { var e = e; if e.foodID == old { e.foodID = new }; return e }
        return switch self {
        case .createFood(old, let d): .createFood(id: new, draft: d)
        case .addEntry(let e): .addEntry(e.replacing(foodID: old, with: new))
        case .updateEntry(let e, let c): .updateEntry(base: renamed(e), change: c)
        case .deleteEntry(let e): .deleteEntry(renamed(e))
        case .restoreEntry(let e): .restoreEntry(renamed(e))
        default: self
        }
    }
}

extension DiaryDay {
    /// The day with the unsent changes on top. When nothing touches the day, the server's numbers stay exactly as they came.
    func applying(_ operations: [DiaryOperation]) -> DiaryDay {
        let mine = operations.filter { $0.dates.contains(date) }
        guard !mine.isEmpty else { return self }
        var d = self
        func index(_ id: String) -> Int? { d.entries.firstIndex { $0.id == id } }
        func place(_ e: DiaryEntry) {
            if let i = index(e.id) { if e.date == date { d.entries[i] = e } else { d.entries.remove(at: i) } }
            else if e.date == date { d.entries.append(e) }
        }
        for op in mine {
            switch op {
            case .addEntry(let e):
                // Already in the server's day: the answer got lost, the entry did not.
                if index(e.id) == nil { d.entries.append(e.entry) }
            case .updateEntry(let base, let change):
                if let i = index(base.id) { place(change.applied(to: d.entries[i])) }
                // Moved here from another day. An entry of this very day that the server no longer has was deleted elsewhere: it stays gone.
                else if let target = change.date, target == date, base.date != date { place(change.applied(to: base)) }
            case .deleteEntry(let e): d.entries.removeAll { $0.id == e.id }
            case .restoreEntry(let e): if index(e.id) == nil { place(e) }
            case .createFood, .logWeight, .deleteWeight: break
            }
        }
        d.recalculate()
        return d
    }
}
