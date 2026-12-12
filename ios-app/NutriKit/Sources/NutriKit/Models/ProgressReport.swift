import Foundation

/// GET /progress. The weekly score and the run of days the server also sends are not shown, so they are not read: see `TargetDays`.
public struct ProgressReport: Codable, Hashable, Sendable {
    public struct Weight: Codable, Hashable, Sendable {
        public var latest: WeightPoint?
        public var first: WeightPoint?
        public var goalKg: Double?
        public var weeklyChangeKg: Double?

        enum CodingKeys: String, CodingKey { case latest, first, goalKg = "goal_kg", weeklyChangeKg = "weekly_change_kg" }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            latest = c.maybe(.latest)
            first = c.maybe(.first)
            goalKg = c.number(.goalKg)
            weeklyChangeKg = c.number(.weeklyChangeKg)
        }
        /// The weight to show as "now": the smoothed trend, else the last measurement.
        public var current: Double? { latest?.trend ?? latest?.kg }
        /// 0...1 of the way from the first weight to the goal; nil without all three.
        public var goalFraction: Double? {
            guard let start = first?.kg, let now = current, let goal = goalKg, start != goal else { return nil }
            return min(1, max(0, (start - now) / (start - goal)))
        }
        public var isGoalReached: Bool {
            guard let now = current, let goal = goalKg else { return false }
            return abs(now - goal) < 0.3
        }
    }
    public struct BodyMeasure: Codable, Hashable, Sendable {
        /// "bodyfat_pct", "waist_cm" ...: also the `kind` of its series.
        public var kind: String
        public var date: DiaryDate
        public var value: Double
    }
    public struct WeekExercise: Codable, Hashable, Sendable {
        public var kcal: Double
        public var minutes: Double
        public var sessions: Int
        /// How many sessions know their calories and their time: the sums count only those (server 0.8.8). An older server does not say,
        /// and then every session is taken as knowing.
        public var kcalKnown: Int
        public var minutesKnown: Int

        enum CodingKeys: String, CodingKey {
            case kcal = "week_kcal", minutes = "week_minutes", sessions = "week_sessions", kcalKnown = "week_kcal_known", minutesKnown = "week_minutes_known"
        }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            kcal = c.number(.kcal) ?? 0
            minutes = c.number(.minutes) ?? 0
            sessions = c.int(.sessions) ?? 0
            kcalKnown = c.int(.kcalKnown) ?? sessions
            minutesKnown = c.int(.minutesKnown) ?? sessions
        }
    }
    public struct Totals: Codable, Hashable, Sendable {
        public var firstDate: DiaryDate?
        public var loggedDays: Int
        public var entries: Int

        enum CodingKeys: String, CodingKey { case firstDate = "first_date", loggedDays = "logged_days", entries }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            firstDate = c.maybe(.firstDate)
            loggedDays = c.int(.loggedDays) ?? 0
            entries = c.int(.entries) ?? 0
        }
    }

    public var today: DiaryDate
    public var weight: Weight
    /// Only the measures that exist.
    public var body: [BodyMeasure]
    public var exercise: WeekExercise?
    public var totals: Totals?

    enum CodingKeys: String, CodingKey { case today, weight, body, exercise, totals }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        today = try c.decode(DiaryDate.self, forKey: .today)
        weight = try c.decode(Weight.self, forKey: .weight)
        exercise = c.maybe(.exercise)
        totals = c.maybe(.totals)
        body = []
        if let b = try? c.nestedContainer(keyedBy: AnyKey.self, forKey: .body) {
            for key in b.allKeys.sorted(by: { $0.stringValue < $1.stringValue }) {
                if let p = b.maybe(key, SeriesPoint.self) { body.append(BodyMeasure(kind: key.stringValue, date: p.date, value: p.value)) }
            }
        }
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(today, forKey: .today)
        try c.encode(weight, forKey: .weight)
        try c.encodeIfPresent(exercise, forKey: .exercise)
        try c.encodeIfPresent(totals, forKey: .totals)
        var b = c.nestedContainer(keyedBy: AnyKey.self, forKey: .body)
        for m in body { try b.encode(SeriesPoint(date: m.date, value: m.value), forKey: AnyKey(m.kind)) }
    }
}

public struct WeightPoint: Codable, Hashable, Sendable {
    public var date: DiaryDate
    public var kg: Double
    public var trend: Double?

    public init(date: DiaryDate, kg: Double, trend: Double? = nil) { self.date = date; self.kg = kg; self.trend = trend }
    enum CodingKeys: String, CodingKey { case date, kg, trend }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let v = c.number(.kg) else { throw DecodingError.dataCorruptedError(forKey: .kg, in: c, debugDescription: "a weight needs kg") }
        self.init(date: try c.decode(DiaryDate.self, forKey: .date), kg: v, trend: c.number(.trend))
    }
}

/// Points for a chart (GET /progress/series).
public struct MetricSeries: Codable, Hashable, Sendable {
    public struct Kind: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let weight = Kind(rawValue: "weight")
        public static let kcal = Kind(rawValue: "kcal")
        public static let bodyFat = Kind(rawValue: "bodyfat_pct")
        public static let waist = Kind(rawValue: "waist_cm")
        public static let chest = Kind(rawValue: "chest_cm")
        public static let arm = Kind(rawValue: "arm_cm")
    }
    public enum Period: Hashable, Sendable {
        case days(Int), all
        var query: String { if case .days(let n) = self { String(n) } else { "all" } }
    }
    public var kind: Kind
    public var points: [SeriesPoint]

    public init(kind: Kind, points: [SeriesPoint]) { self.kind = kind; self.points = points }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        points = try c.requiredList(.points)
    }
}

public struct SeriesPoint: Codable, Hashable, Sendable {
    public var date: DiaryDate
    public var value: Double
    /// Weight only: the smoothed trend.
    public var trend: Double?
    /// Calories only: some entries of the day do not know theirs, so the value is a lower bound ("≥").
    public var isIncomplete: Bool

    public init(date: DiaryDate, value: Double, trend: Double? = nil, isIncomplete: Bool = false) {
        self.date = date; self.value = value; self.trend = trend; self.isIncomplete = isIncomplete
    }
    enum CodingKeys: String, CodingKey { case date, value, trend, isIncomplete = "incomplete" }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let v = c.number(.value) else { throw DecodingError.dataCorruptedError(forKey: .value, in: c, debugDescription: "a point needs a value") }
        self.init(date: try c.decode(DiaryDate.self, forKey: .date), value: v, trend: c.number(.trend), isIncomplete: c.flag(.isIncomplete) ?? false)
    }
}

/// Calories and macros by day (GET /stats).
public struct PeriodStats: Codable, Hashable, Sendable {
    public struct Day: Codable, Hashable, Sendable {
        public var date: DiaryDate
        public var entries: Int
        /// nil: no entry of the day knows it.
        public var totals: Nutrients
        /// Known only in part: the value is a lower bound.
        public var incomplete: [Nutrient]

        enum CodingKeys: String, CodingKey { case date, entries, incomplete }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            date = try c.decode(DiaryDate.self, forKey: .date)
            entries = c.int(.entries) ?? 0
            incomplete = c.list(.incomplete, String.self).compactMap(Nutrient.init(rawValue:))
            totals = try Nutrients(from: decoder)
        }
        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(date, forKey: .date)
            try c.encode(entries, forKey: .entries)
            try c.encode(incomplete, forKey: .incomplete)
            try totals.encode(to: encoder)
        }
    }
    public var from: DiaryDate
    public var to: DiaryDate
    public var today: DiaryDate
    /// Only days with entries.
    public var days: [Day]
    public var loggedDays: Int
    /// Over the days where every entry knows the nutrient; nil when there is no such day.
    public var average: Nutrients
    public var goals: Goals?
    /// Every nutrient as a daily average, by its code. nil: an older server.
    public var nutrients: [String: NutrientSum]?
    /// The norms of the last day of the period.
    public var norms: [String: NutrientNorm]?

    enum CodingKeys: String, CodingKey { case from, to, today, days, loggedDays = "logged_days", average, goals, nutrients, norms }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        from = try c.decode(DiaryDate.self, forKey: .from)
        to = try c.decode(DiaryDate.self, forKey: .to)
        today = c.maybe(.today) ?? to
        days = try c.requiredList(.days)
        loggedDays = c.int(.loggedDays) ?? days.count
        average = c.maybe(.average) ?? Nutrients()
        goals = c.maybe(.goals)
        nutrients = c.byCode(.nutrients)
        norms = c.byCode(.norms)
    }
}
