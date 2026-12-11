import Foundation

/// One entry of the diary on its way to Apple Health. The package knows nothing of HealthKit: the app turns `values` into samples.
public struct HealthFoodSample: Codable, Hashable, Sendable, Identifiable {
    /// The id of the entry: the same entry always replaces its own copy.
    public var id: String
    /// Grows with every change of the entry; Health ignores a copy that is not newer.
    public var version: Int
    public var name: String
    public var moment: Date
    /// For the amount eaten. Unknown stays unknown: it is not written.
    public var nutrients: Nutrients

    public init(id: String, version: Int, name: String, moment: Date, nutrients: Nutrients) {
        self.id = id; self.version = version; self.name = name; self.moment = moment; self.nutrients = nutrients
    }
    public init(_ entry: DiaryEntry, version: Int, timeZone: TimeZone, now: Date = Date()) {
        self.init(id: entry.id, version: version, name: entry.name, moment: Self.moment(of: entry, in: timeZone, now: now), nutrients: entry.nutrients)
    }

    /// One number for Health.
    public struct Value: Hashable, Sendable {
        public enum Unit: String, Hashable, Sendable { case kilocalorie, gram }
        public var nutrient: Nutrient
        /// Salt is already turned into sodium.
        public var amount: Double
        public var unit: Unit
        public var syncIdentifier: String
    }
    /// What is known, and only that: a known 0 is written, an unknown value is left out. Empty without calories: such a meal is not written
    /// at all, because Health would show it as one without energy.
    public var values: [Value] {
        guard nutrients.kcal != nil else { return [] }
        return Nutrient.allCases.compactMap { n in
            guard let v = nutrients[n], v.isFinite, v >= 0 else { return nil }
            // Salt = sodium x 2.5, as on EU labels.
            return Value(nutrient: n, amount: n == .salt ? v / 2.5 : v, unit: n == .kcal ? .kilocalorie : .gram, syncIdentifier: Self.syncIdentifier(id, n))
        }
    }
    public var syncIdentifier: String { Self.syncIdentifier(id) }
    public static func syncIdentifier(_ entryID: String) -> String { "nutri.entry.\(entryID)" }
    public static func syncIdentifier(_ entryID: String, _ nutrient: Nutrient) -> String { "\(syncIdentifier(entryID)).\(nutrient.rawValue)" }

    /// The diary knows the day and the meal, not the hour. The time of writing is used when it fits both ("lunch" noted at 13:20), otherwise
    /// the usual hour of the meal. Never in the future.
    public static func moment(of entry: DiaryEntry, in timeZone: TimeZone, now: Date = Date()) -> Date {
        if let t = entry.createdAt, t <= now, DiaryDate(t, in: timeZone) == entry.date, Meal.forHour(DiaryClock.hour(t, in: timeZone)) == entry.meal { return t }
        let hour = switch entry.meal { case .breakfast: 8; case .lunch: 13; case .snack: 16; case .dinner: 19 }
        return max(entry.date.start(in: timeZone), min(entry.date.moment(hour: hour, in: timeZone), now))
    }
}

/// A weight the person has entered in nutri. Never send one that came from Health: it would be there twice.
public struct HealthWeightSample: Codable, Hashable, Sendable, Identifiable {
    /// One weight a day, as in the diary: the day itself.
    public var id: String
    public var version: Int
    public var moment: Date
    public var kg: Double

    public init(id: String, version: Int, moment: Date, kg: Double) { self.id = id; self.version = version; self.moment = moment; self.kg = kg }
    /// For today the moment is now, for an earlier day its morning.
    public init(kg: Double, on date: DiaryDate, timeZone: TimeZone, now: Date = Date()) {
        self.init(id: date.description, version: Int(now.timeIntervalSince1970),
                  moment: DiaryDate(now, in: timeZone) == date ? now : date.moment(hour: 8, in: timeZone), kg: kg)
    }
    public var syncIdentifier: String { "nutri.weight.\(id)" }
}

/// Writing to Apple Health, done by the app.
public protocol HealthWriter: Sendable {
    /// Adds meals or replaces their earlier copies.
    func save(_ meals: [HealthFoodSample]) async throws
    /// Entries that are gone from the diary. Ids that were never written are fine.
    func deleteMeals(_ ids: [String]) async throws
    func save(_ weighing: HealthWeightSample) async throws
    func deleteWeighings(_ ids: [String]) async throws
    /// Meals, their values and weights: everything the app has ever written, also from an earlier installation. An error means that something
    /// may still be there.
    /// - Parameter knowsOfMeals: there are meals in Health for sure, so "nothing may be touched" is an error.
    func deleteEverything(knowsOfMeals: Bool) async throws
}
