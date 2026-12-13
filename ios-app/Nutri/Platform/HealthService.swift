import Foundation
import HealthKit
import NutriKit

/// What the person can let nutri write.
enum HealthTopic: Sendable, Hashable, CaseIterable { case food, weight }
/// What the person can let nutri read.
enum HealthReading: Sendable, Hashable, CaseIterable { case weight, activity }

/// HealthKit tells an app only about its permission to write. A refusal to read looks exactly like "there is no data", so the screens
/// must never say "no access" about reading: at most "no data in Health, or nutri may not read it".
enum HealthWriteAccess: Sendable, Hashable {
    case notAsked
    case allowed
    /// Energy is allowed, some nutrients are not: meals are written without them.
    case partial
    /// Nothing will be written. HealthKit does not ask twice: the way back is in the Health app.
    case denied
}

enum HealthFailure: Error, Equatable {
    /// An iPhone of a company profile without Health, or a device that has none.
    case notAvailable
    /// The person has not allowed writing, or has taken it back.
    case notAllowed
    /// The phone is locked: the data is encrypted, try again later.
    case locked
}

/// nil: no data, or nutri may not read it. Never 0 for "unknown".
struct HealthActivity: Sendable, Hashable {
    var steps: Int?
    var activeKcal: Double?
    var isEmpty: Bool { steps == nil && activeKcal == nil }
}

struct HealthWeight: Sendable, Hashable, Identifiable {
    var id: UUID
    var moment: Date
    var kg: Double
}

struct HealthWeightChanges: Sendable {
    /// Oldest first. Weights nutri itself has written are left out, otherwise they would come back as new ones.
    var added: [HealthWeight]
    /// Ids that are gone. An id may be unknown to the app: then there is nothing to do.
    var deleted: [UUID]
    /// Keep it and pass it next time, after the changes are stored.
    var anchor: Data?
}

/// Meals and weights are written through `HealthWriter`. Meals: never by hand, only with `DiaryStore.updateHealth` and `removeFromHealth`,
/// which remember what is already there. Writing and deleting throw `HealthFailure`: `.notAllowed` also for a deletion, so that nutri does not
/// forget entries it was not let to remove.
protocol HealthServing: HealthWriter {
    var isAvailable: Bool { get }
    func writeAccess(_ topic: HealthTopic) -> HealthWriteAccess
    /// false: the system sheet would not appear any more (everything was asked once), so a switch that does nothing needs "Open Health".
    func willAsk(write: Set<HealthTopic>, read: Set<HealthReading>) async -> Bool
    /// Shows the system sheet, only for what was not asked yet. Returning without an error says nothing about the answer:
    /// look at `writeAccess` for writing; for reading there is no answer to look at.
    func requestAccess(write: Set<HealthTopic>, read: Set<HealthReading>) async throws
    /// Steps and active energy of a day. Steps are for the screen only and never leave the phone. With "Count activity" on, the active energy
    /// of a day goes to the server as one number and is added to that day's target (`AppModel.sendBurned`).
    func activity(on day: DiaryDate, in timeZone: TimeZone) async throws -> HealthActivity
    /// Weights since `start`, first everything after `anchor`, then every change while the loop runs. Run it while the app is open.
    func weights(since start: Date, after anchor: Data?) -> AsyncThrowingStream<HealthWeightChanges, any Error>
}

struct HealthService: HealthServing {
    private let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    // MARK: Types

    /// Our nutrients in Health. Carbs go as they are in nutri, without fiber; Health has no field to say so.
    static func healthType(_ nutrient: Nutrient) -> HKQuantityType {
        switch nutrient {
        case .kcal: HKQuantityType(.dietaryEnergyConsumed)
        case .protein: HKQuantityType(.dietaryProtein)
        case .fat: HKQuantityType(.dietaryFatTotal)
        case .saturatedFat: HKQuantityType(.dietaryFatSaturated)
        case .carbs: HKQuantityType(.dietaryCarbohydrates)
        case .sugars: HKQuantityType(.dietarySugar)
        case .fiber: HKQuantityType(.dietaryFiber)
        case .salt: HKQuantityType(.dietarySodium)
        }
    }
    private static var foodTypes: [HKQuantityType] { Nutrient.allCases.map(healthType) }
    /// Permission is asked for every nutrient; for the correlation itself it must not be asked.
    private static func writeTypes(_ topic: HealthTopic) -> [HKQuantityType] { topic == .food ? foodTypes : [HKQuantityType(.bodyMass)] }
    private static func readTypes(_ reading: HealthReading) -> [HKQuantityType] {
        reading == .weight ? [HKQuantityType(.bodyMass)] : [HKQuantityType(.stepCount), HKQuantityType(.activeEnergyBurned)]
    }
    private func mayWrite(_ type: HKQuantityType) -> Bool { store.authorizationStatus(for: type) == .sharingAuthorized }

    // MARK: Permissions

    func writeAccess(_ topic: HealthTopic) -> HealthWriteAccess {
        let types = Self.writeTypes(topic)
        let states = types.map { store.authorizationStatus(for: $0) }
        // Without energy a meal is not written at all, so energy decides. It is the first of the food types.
        switch states[0] {
        case .sharingAuthorized: return states.allSatisfy { $0 == .sharingAuthorized } ? .allowed : .partial
        case .notDetermined: return .notAsked
        default: return .denied
        }
    }
    func willAsk(write: Set<HealthTopic>, read: Set<HealthReading>) async -> Bool {
        guard isAvailable else { return false }
        let (share, reading) = Self.request(write, read)
        return (try? await store.statusForAuthorizationRequest(toShare: share, read: reading)) == .shouldRequest
    }
    func requestAccess(write: Set<HealthTopic>, read: Set<HealthReading>) async throws {
        guard isAvailable else { throw HealthFailure.notAvailable }
        let (share, reading) = Self.request(write, read)
        do { try await store.requestAuthorization(toShare: share, read: reading) } catch { throw Self.failure(error) }
    }
    private static func request(_ write: Set<HealthTopic>, _ read: Set<HealthReading>) -> (Set<HKSampleType>, Set<HKObjectType>) {
        (Set(write.flatMap(writeTypes)), Set(read.flatMap(readTypes)))
    }

    // MARK: Writing

    /// A meal without known calories is not written, and its earlier copy is removed.
    func save(_ meals: [HealthFoodSample]) async throws {
        guard !meals.isEmpty else { return }
        guard isAvailable else { throw HealthFailure.notAvailable }
        // One forbidden type inside makes Health refuse the whole meal, so only the allowed ones go in.
        let allowed = Nutrient.allCases.filter { mayWrite(Self.healthType($0)) }
        guard allowed.contains(.kcal) else { throw HealthFailure.notAllowed }
        let written = meals.filter { !$0.values.isEmpty }
        do { if !written.isEmpty { try await store.save(written.map { Self.correlation($0, Set(allowed)) }) } } catch { throw Self.failure(error) }
        // The new copy replaces the old one value by value. A value that has become unknown has no new copy: the old one is removed here.
        for nutrient in allowed {
            try await delete(Self.healthType(nutrient), written.filter { meal in !meal.values.contains { $0.nutrient == nutrient } }
                .map { HealthFoodSample.syncIdentifier($0.id, nutrient) })
        }
        try await deleteMeals(meals.filter(\.values.isEmpty).map(\.id))
    }

    func deleteMeals(_ ids: [String]) async throws {
        guard isAvailable, !ids.isEmpty else { return }
        guard mayWrite(Self.healthType(.kcal)) else { throw HealthFailure.notAllowed }
        try await deleteCorrelations(HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier,
                                                                 allowedValues: ids.map { HealthFoodSample.syncIdentifier($0) }))
        // Deleting a correlation leaves the values inside it, and they alone make the totals of the day: each is deleted by itself.
        for nutrient in Nutrient.allCases where mayWrite(Self.healthType(nutrient)) {
            try await delete(Self.healthType(nutrient), ids.map { HealthFoodSample.syncIdentifier($0, nutrient) })
        }
    }

    /// Found first and deleted as objects: `deleteObjects(of:predicate:)` wants a permission for the type, and for a correlation there is none
    /// to ask for. If Health refuses here too, an empty meal stays in its list, which adds nothing to any total.
    private func deleteCorrelations(_ predicate: NSPredicate) async throws {
        let query = HKSampleQueryDescriptor(predicates: [.correlation(type: HKCorrelationType(.food), predicate: predicate)], sortDescriptors: [])
        do {
            let found = try await query.result(for: store)
            if !found.isEmpty { try await store.delete(found) }
        } catch {
            let failure = Self.failure(error)
            if !Self.isNoData(error), failure as? HealthFailure != .notAllowed { throw failure }
        }
    }

    func save(_ weighing: HealthWeightSample) async throws {
        guard isAvailable else { throw HealthFailure.notAvailable }
        guard mayWrite(HKQuantityType(.bodyMass)) else { throw HealthFailure.notAllowed }
        let sample = HKQuantitySample(type: HKQuantityType(.bodyMass), quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: weighing.kg),
                                      start: weighing.moment, end: weighing.moment, metadata: Self.metadata(weighing.syncIdentifier, weighing.version))
        do { try await store.save([sample]) } catch { throw Self.failure(error) }
    }
    func deleteWeighings(_ ids: [String]) async throws {
        guard isAvailable, !ids.isEmpty else { return }
        guard mayWrite(HKQuantityType(.bodyMass)) else { throw HealthFailure.notAllowed }
        try await delete(HKQuantityType(.bodyMass), ids.map { HealthWeightSample(id: $0, version: 0, moment: .distantPast, kg: 0).syncIdentifier })
    }

    /// By the source, not by what the app remembers: samples of an earlier installation go too. Health deletes only what this app has written.
    func deleteEverything(knowsOfMeals: Bool) async throws {
        guard isAvailable else { return }
        let types = HealthTopic.allCases.flatMap(Self.writeTypes), allowed = types.filter(mayWrite)
        // Never asked: nothing can be there. Closed by the person: nutri may not remove it, and says so instead of "removed".
        let isClosed = allowed.isEmpty && types.contains { store.authorizationStatus(for: $0) == .sharingDenied }
        if isClosed || (knowsOfMeals && !mayWrite(Self.healthType(.kcal))) { throw HealthFailure.notAllowed }
        guard !allowed.isEmpty else { return }
        let mine = HKQuery.predicateForObjects(from: HKSource.default())
        try await deleteCorrelations(mine)
        for type in allowed { try await delete(type, mine) }
    }

    /// Deletes our own samples by their sync ids.
    private func delete(_ type: HKSampleType, _ syncIDs: [String]) async throws {
        guard !syncIDs.isEmpty else { return }
        try await delete(type, HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: syncIDs))
    }
    /// Nothing found is not an error.
    private func delete(_ type: HKSampleType, _ predicate: NSPredicate) async throws {
        do { _ = try await store.deleteObjects(of: type, predicate: predicate) } catch {
            if !Self.isNoData(error) { throw Self.failure(error) }
        }
    }

    private static func correlation(_ meal: HealthFoodSample, _ allowed: Set<Nutrient>) -> HKCorrelation {
        let samples = meal.values.filter { allowed.contains($0.nutrient) }.map { value in
            HKQuantitySample(type: healthType(value.nutrient), quantity: quantity(value), start: meal.moment, end: meal.moment,
                             metadata: metadata(value.syncIdentifier, meal.version, food: meal.name))
        }
        return HKCorrelation(type: HKCorrelationType(.food), start: meal.moment, end: meal.moment, objects: Set(samples),
                             metadata: metadata(meal.syncIdentifier, meal.version, food: meal.name))
    }
    static func quantity(_ value: HealthFoodSample.Value) -> HKQuantity {
        HKQuantity(unit: value.unit == .kilocalorie ? .kilocalorie() : .gram(), doubleValue: value.amount)
    }
    private static func metadata(_ syncID: String, _ version: Int, food: String? = nil) -> [String: Any] {
        var m: [String: Any] = [HKMetadataKeySyncIdentifier: syncID, HKMetadataKeySyncVersion: NSNumber(value: version), HKMetadataKeyWasUserEntered: true]
        if let food, !food.isEmpty { m[HKMetadataKeyFoodType] = food }
        return m
    }

    // MARK: Reading

    func activity(on day: DiaryDate, in timeZone: TimeZone) async throws -> HealthActivity {
        guard isAvailable else { return HealthActivity() }
        let interval = DateInterval(start: day.start(in: timeZone), end: day.adding(days: 1).start(in: timeZone))
        async let steps = sum(.stepCount, .count(), interval)
        async let energy = sum(.activeEnergyBurned, .kilocalorie(), interval)
        return HealthActivity(steps: try await steps.map { Int($0.rounded()) }, activeKcal: try await energy)
    }
    /// The sum Health itself shows: the watch and the phone counting the same steps are not added up.
    private func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ interval: DateInterval) async throws -> Double? {
        let samples = HKSamplePredicate.quantitySample(type: HKQuantityType(id), predicate: HKQuery.predicateForSamples(withStart: interval.start, end: interval.end, options: .strictStartDate))
        do {
            return try await HKStatisticsQueryDescriptor(predicate: samples, options: .cumulativeSum).result(for: store)?.sumQuantity()?.doubleValue(for: unit)
        } catch {
            if Self.isNoData(error) { return nil }
            throw Self.failure(error)
        }
    }

    func weights(since start: Date, after anchor: Data?) -> AsyncThrowingStream<HealthWeightChanges, any Error> {
        AsyncThrowingStream { continuation in
            guard isAvailable else { return continuation.finish() }
            let task = Task {
                do {
                    let mine = Bundle.main.bundleIdentifier
                    let from = anchor.flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0) }
                    let predicate = HKQuery.predicateForSamples(withStart: start, end: nil, options: .strictStartDate)
                    let query = HKAnchoredObjectQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.bodyMass), predicate: predicate)], anchor: from)
                    for try await update in query.results(for: store) {
                        let added = update.addedSamples.filter { $0.sourceRevision.source.bundleIdentifier != mine }.sorted { $0.startDate < $1.startDate }
                        continuation.yield(HealthWeightChanges(
                            added: added.map { HealthWeight(id: $0.uuid, moment: $0.startDate, kg: $0.quantity.doubleValue(for: .gramUnit(with: .kilo))) },
                            deleted: update.deletedObjects.map(\.uuid),
                            anchor: try? NSKeyedArchiver.archivedData(withRootObject: update.newAnchor, requiringSecureCoding: true)))
                    }
                    continuation.finish()
                } catch {
                    if Self.isNoData(error) || error is CancellationError { continuation.finish() } else { continuation.finish(throwing: Self.failure(error)) }
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Errors

    private static func isNoData(_ error: any Error) -> Bool { (error as? HKError)?.code == .errorNoData }
    private static func failure(_ error: any Error) -> any Error {
        switch (error as? HKError)?.code {
        case .errorHealthDataUnavailable, .errorHealthDataRestricted: HealthFailure.notAvailable
        case .errorAuthorizationDenied, .errorAuthorizationNotDetermined: HealthFailure.notAllowed
        case .errorDatabaseInaccessible: HealthFailure.locked
        default: error
        }
    }
}

/// For previews, tests and the simulator: a Health of its own in memory.
actor HealthStandIn: HealthServing {
    nonisolated let isAvailable = true
    nonisolated let access: HealthWriteAccess
    private let today: HealthActivity
    private let history: [HealthWeight]
    private(set) var meals: [String: HealthFoodSample] = [:]
    private(set) var weighings: [String: HealthWeightSample] = [:]

    init(access: HealthWriteAccess = .allowed, activity: HealthActivity = HealthActivity(steps: 6240, activeKcal: 312), weights: [HealthWeight] = []) {
        self.access = access; today = activity; history = weights
    }
    nonisolated func writeAccess(_ topic: HealthTopic) -> HealthWriteAccess { access }
    func willAsk(write: Set<HealthTopic>, read: Set<HealthReading>) -> Bool { access == .notAsked }
    func requestAccess(write: Set<HealthTopic>, read: Set<HealthReading>) {}
    func save(_ meals: [HealthFoodSample]) { for m in meals { self.meals[m.id] = m.values.isEmpty ? nil : m } }
    func deleteMeals(_ ids: [String]) { for id in ids { meals[id] = nil } }
    func save(_ weighing: HealthWeightSample) { weighings[weighing.id] = weighing }
    func deleteWeighings(_ ids: [String]) { for id in ids { weighings[id] = nil } }
    func deleteEverything(knowsOfMeals: Bool) throws {
        if access == .denied { throw HealthFailure.notAllowed }
        meals = [:]
        weighings = [:]
    }
    func activity(on day: DiaryDate, in timeZone: TimeZone) -> HealthActivity { today }
    nonisolated func weights(since start: Date, after anchor: Data?) -> AsyncThrowingStream<HealthWeightChanges, any Error> {
        AsyncThrowingStream {
            $0.yield(HealthWeightChanges(added: history.filter { $0.moment >= start }, deleted: [], anchor: nil))
            $0.finish()
        }
    }
}
