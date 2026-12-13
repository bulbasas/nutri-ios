import Foundation
import NutriKit

// Apple Health for the whole app. The switches are in Profile > Apple Health and call the methods here; everything else happens by itself:
// the diary is written after every change, after `sync`, when the app opens and in the background.
//
//     let access = try await app.writeFoodToHealth(true)      // shows the question of iOS once; throws HealthFailure
//     if access == .denied { /* "closed in Settings", SystemLinks.healthApp */ }
//     try await app.readFromHealth(.activity, true)
//     app.settings.health.writesFood                          // what the switch shows
//     app.healthFailure                                       // why the last writing failed, for a line on that screen
extension AppModel {
    /// Writing food. On: only what is logged from today on goes to Health. Off: nothing is written any more, what is there stays.
    /// The switch stays off when the person has closed the question (`.notAsked`) or has said no (`.denied`).
    @discardableResult
    func writeFoodToHealth(_ on: Bool) async throws -> HealthWriteAccess {
        guard on else {
            settings.health.foodSince = nil
            return platform.health.writeAccess(.food)
        }
        let access = try await askToWrite(.food)
        guard access == .allowed || access == .partial else { return access }
        if settings.health.foodSince == nil { settings.health.foodSince = today }
        await updateHealth()
        return access
    }
    /// Writing the weight typed into nutri. Weights that came from Health are never written back.
    @discardableResult
    func writeWeightToHealth(_ on: Bool) async throws -> HealthWriteAccess {
        guard on else {
            settings.health.writesWeight = false
            return platform.health.writeAccess(.weight)
        }
        let access = try await askToWrite(.weight)
        settings.health.writesWeight = access == .allowed || access == .partial
        return access
    }
    private func askToWrite(_ topic: HealthTopic) async throws -> HealthWriteAccess {
        try await platform.health.requestAccess(write: [topic], read: [])
        return platform.health.writeAccess(topic)
    }

    /// Reading. iOS does not say whether the person has allowed it: without data say "no data", never "no access".
    func readFromHealth(_ reading: HealthReading, _ on: Bool) async throws {
        if on { try await platform.health.requestAccess(write: [], read: [reading]) }
        switch reading {
        case .activity: settings.health.readsActivity = on
        case .weight:
            settings.health.readsWeight = on
            if !on { addHealthWeightsToDiary(false) }
        }
    }
    /// The second switch under "Weight": weights of Health from today on go to the diary, so to the server and to a connected AI too.
    func addHealthWeightsToDiary(_ on: Bool) {
        settings.health.weightSince = on ? today : nil
        settings.health.weightAnchor = nil
        followHealthWeights()
    }

    /// nutri was let to write something, so something of it may be in Health, and nutri may remove it.
    var mayRemoveFromHealth: Bool {
        platform.health.isAvailable && HealthTopic.allCases.contains { [.allowed, .partial].contains(platform.health.writeAccess($0)) }
    }
    /// Takes all food and weight nutri has written out of Health and stops writing. Returning without an error means that nothing is left.
    func removeFromHealth() async throws {
        settings.health.foodSince = nil
        try await session.removeFromHealth(with: platform.health)
        // Food is checked by what was written. Weight is not remembered: it was switched on, and now Health lets nobody touch it.
        if settings.health.writesWeight, platform.health.writeAccess(.weight) == .denied { throw HealthFailure.notAllowed }
        settings.health.writesWeight = false
    }

    /// The capsule that says why nothing was removed.
    func reportHealth(_ error: any Error) {
        guard let text = ProfileHealthText.failure(error) else { return }
        notice = UndoNotice(text)
        play(.failed)
    }

    /// "Count activity" (Profile > Daily targets). On: reading activity is asked for, and the saved target becomes that of a sedentary person.
    /// Returns how the target moved, for a line on that screen.
    func countActivity(_ mode: ActivityMode) async throws -> ActivityModeAnswer? {
        guard let store else { return nil }
        if mode != .off, platform.health.isAvailable, !settings.health.readsActivity { try? await readFromHealth(.activity, true) }
        let answer = try await store.setActivityMode(mode)
        await sendBurned()
        return answer
    }
    /// The active energy of Health for today and yesterday goes to the server, so that the site and a connected AI see the same target of the day.
    /// Only for days whose target counts activity, and only while reading activity is on. Sent again when Health counts more.
    func sendBurned() async {
        guard let store, settings.health.readsActivity, platform.health.isAvailable else { return }
        let zone = clock.timeZone
        for date in [today.adding(days: -1), today] {
            guard await store.day(date).day.activity != nil,
                  let kcal = try? await platform.health.activity(on: date, in: zone).activeKcal else { continue }
            _ = try? await store.takeBurned(kcal, on: date, from: .appleHealth)
        }
    }

    /// Writes what is new, changed or deleted in the diary. Without changes it does nothing.
    func updateHealth() async {
        await sendBurned()
        guard let store, let since = settings.health.foodSince else { return }
        do {
            try await store.updateHealth(with: platform.health, since: since)
            healthFailure = nil
        } catch let failure as HealthFailure {
            // A locked phone is not a failure: the next opening of the app does the rest.
            if failure != .locked { healthFailure = failure }
        } catch {}
    }

    /// Listens to the weights of Health while the app is open. Called when the diary opens and when the switch changes.
    func followHealthWeights() {
        healthWeights?.cancel()
        guard store != nil, let since = settings.health.weightSince else { return }
        let start = since.start(in: clock.timeZone), anchor = settings.health.weightAnchor
        healthWeights = Task { [weak self, platform] in
            do {
                for try await changes in platform.health.weights(since: start, after: anchor) {
                    guard let self, !Task.isCancelled else { return }
                    await self.take(changes)
                }
            } catch {}
        }
    }
    /// One weight a day, the latest one. Deletions in Health change nothing in the diary.
    private func take(_ changes: HealthWeightChanges) async {
        guard let store else { return }
        let zone = clock.timeZone
        let latest = Dictionary(changes.added.map { (DiaryDate($0.moment, in: zone), $0.kg) }) { $1 }
        for (date, kg) in latest.sorted(by: { $0.key < $1.key }) where date <= today {
            guard (try? await store.logWeight(kg, on: date)) != nil else { return }
        }
        if let anchor = changes.anchor { settings.health.weightAnchor = anchor }
        if !latest.isEmpty { await sync() }
    }
}
