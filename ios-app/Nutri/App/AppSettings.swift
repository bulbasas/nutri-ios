import Foundation
import NutriKit
import Observation

/// What the person has chosen on this phone. It is not part of the account and, except the appearance, goes away on sign-out.
@MainActor @Observable
final class AppSettings {
    var reminders: ReminderSettings { didSet { save(reminders, "reminders") } }
    /// Until when the person has seen what the AI has logged: newer entries are marked once. See `AppModel.isNew`.
    var aiSeenAt: Date? { didSet { save(aiSeenAt, "aiSeenAt") } }
    /// Whose settings these are. Another person who signs in after an expired session must not get the switches of Health and the reminders.
    var personID: String? { didSet { save(personID, "personID") } }
    /// The time zone of the iPhone for which the person has hidden the offer to move the diary to it. See `AppModel.offeredTimeZone`.
    var hiddenTimeZone: String? { didSet { save(hiddenTimeZone, "hiddenTimeZone") } }
    /// The person has closed "Your daily target" on the page of today: it does not come back by itself. See `AppModel.offersBegin`.
    var isBeginClosed: Bool { didSet { save(isBeginClosed, "isBeginClosed") } }
    /// Light, dark or as the iPhone has it. `RootView` applies it. Stays on sign-out: it is about the phone, not about the account.
    var appearance: Appearance { didSet { save(appearance, "appearance") } }
    /// Apple Health. Everything is off until the person turns it on. Screens read it; to change it call the methods of AppModel+Health.swift,
    /// which ask iOS first.
    var health: HealthSettings { didSet { save(health, "health") } }

    enum Appearance: String, Codable, CaseIterable, Sendable { case system, light, dark }

    struct HealthSettings: Codable, Hashable, Sendable {
        /// The day the person has switched the writing of food on: nothing older goes to Health. nil: off.
        var foodSince: DiaryDate?
        var writesFood: Bool { foodSince != nil }
        var writesWeight = false
        var readsWeight = false
        /// Weights of Health from this day on go to the diary (the second switch under `readsWeight`). nil: off.
        var weightSince: DiaryDate?
        var addsWeightToDiary: Bool { weightSince != nil }
        /// Where the reading of weights has stopped.
        var weightAnchor: Data?
        var readsActivity = false
    }

    @ObservationIgnored private let store: UserDefaults

    init(_ store: UserDefaults = .standard) {
        self.store = store
        reminders = Self.load(store, "reminders") ?? ReminderSettings()
        health = Self.load(store, "health") ?? HealthSettings()
        aiSeenAt = Self.load(store, "aiSeenAt")
        personID = Self.load(store, "personID")
        hiddenTimeZone = Self.load(store, "hiddenTimeZone")
        isBeginClosed = Self.load(store, "isBeginClosed") ?? false
        appearance = Self.load(store, "appearance") ?? .system
    }

    func reset() {
        reminders = ReminderSettings()
        health = HealthSettings()
        aiSeenAt = nil
        personID = nil
        hiddenTimeZone = nil
        isBeginClosed = false
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { store.set(data, forKey: "settings." + key) }
    }
    private static func load<T: Decodable>(_ store: UserDefaults, _ key: String) -> T? {
        store.data(forKey: "settings." + key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
