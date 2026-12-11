import Foundation

/// The little the widgets, the lock screen and Siri need. The app writes it to the App Group after every change; widgets only read it.
public struct DiarySnapshot: Codable, Hashable, Sendable {
    public var date: DiaryDate
    public var timeZoneID: String
    public var updatedAt: Date
    /// nil: no entry knows its calories.
    public var eatenKcal: Double?
    public var goalKcal: Double?
    /// Negative when over the target; nil without a target or when the calories are unknown.
    public var remainingKcal: Double?
    public var protein: Double?
    public var fat: Double?
    public var carbs: Double?
    public var goalProtein: Double?
    public var goalFat: Double?
    public var goalCarbs: Double?
    /// The calories by meal (breakfast, lunch, dinner, snack; unknown is nil) and the part logged by an AI.
    public var scale: DayScale
    /// The calories of some entries are unknown: eaten is "at least", remaining is "at most".
    public var isIncomplete: Bool
    /// Which of kcal, protein, fat and carbs are not known for every entry. nil in a file written before this field: use `isPartial`.
    public var incomplete: [Nutrient]?
    /// The app has seen this day on the server. false: only what was logged on this phone offline.
    public var hasServerData: Bool

    public init(_ day: DiaryDay, hasServerData: Bool, timeZoneID: String, updatedAt: Date) {
        date = day.date
        self.timeZoneID = timeZoneID
        self.updatedAt = updatedAt
        eatenKcal = day.totals.kcal
        goalKcal = day.goals?.kcal
        remainingKcal = day.remaining?.kcal
        protein = day.totals.protein; fat = day.totals.fat; carbs = day.totals.carbs
        goalProtein = day.goals?.protein; goalFat = day.goals?.fat; goalCarbs = day.goals?.carbs
        scale = day.scale
        isIncomplete = day.isIncomplete(.kcal)
        incomplete = [.kcal, .protein, .fat, .carbs].filter(day.isIncomplete)
        self.hasServerData = hasServerData
    }

    /// Show "≥" at this sum: some entries do not know the value. An older file knows it only for the calories, so there it stands for all.
    public func isPartial(_ nutrient: Nutrient) -> Bool { incomplete?.contains(nutrient) ?? isIncomplete }

    /// 0...1 of the target for a ring; nil when there is nothing certain to draw.
    public var fraction: Double? {
        guard let eaten = eatenKcal, let goal = goalKcal, goal > 0 else { return nil }
        return min(1, max(0, eaten / goal))
    }

    /// What may be shown at this moment.
    public enum Content: Hashable, Sendable {
        case today(DiarySnapshot)
        /// The snapshot is of another day: show the target at most, never yesterday's numbers as today's.
        case newDay(goalKcal: Double?)
        /// Signed out, or the app has not been opened yet.
        case none
    }
    public static func content(_ snapshot: DiarySnapshot?, at moment: Date) -> Content {
        guard let s = snapshot else { return .none }
        let today = DiaryDate(moment, in: s.timeZone)
        return s.date == today ? .today(s) : .newDay(goalKcal: s.goalKcal)
    }
    /// When the widget has to be drawn again by itself: the next midnight of the diary.
    public static func nextChange(_ snapshot: DiarySnapshot?, after moment: Date) -> Date? {
        guard let s = snapshot else { return nil }
        return DiaryDate(moment, in: s.timeZone).adding(days: 1).start(in: s.timeZone)
    }
    private var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
}

/// The snapshot's file in the App Group folder.
public struct SnapshotStore: Sendable {
    private let file: DiskFile<DiarySnapshot>
    public init(folder: URL) { file = DiskFile(folder.appendingPathComponent("diary-snapshot.json")) }

    /// nil when there is none or it cannot be read. Never deletes: the widget only reads.
    public func load() -> DiarySnapshot? { (try? file.load())?.value }
    public func save(_ snapshot: DiarySnapshot) throws { try file.save(snapshot, at: snapshot.updatedAt) }
    /// At sign-out, account deletion and withdrawn consent.
    public func erase() { file.remove() }
}
