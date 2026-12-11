import NutriKit
import SwiftUI
import UIKit

// What the diary asks for besides logging, changing and deleting: repeating a meal, photos, the marks of the AI.
extension AppModel {
    /// "Like yesterday": copies a meal of another day to the day on the screen, with "Undo". It needs the network: sent twice, it would
    /// double the meal. The capsule says why when it fails.
    @discardableResult
    func repeatMeal(_ meal: Meal, from source: DiaryDate) async -> Bool {
        guard let store, !isCopying else { return false }
        isCopying = true
        defer { isCopying = false }
        let target = date
        return await attempt {
            let before = Set(await store.day(target).day.entries.map(\.id))
            let after = try await store.copyMeal(meal, from: source, to: target)
            let copies = after.day.entries.filter { !before.contains($0.id) }
            await readDay()
            play(.saved)
            notice = UndoNotice(String(localized: "Logged: \(meal.title)")) { [weak self] in
                Task { await self?.change(.deleted) { store in for entry in copies { try await store.delete(entry) } } }
            }
        }
    }

    /// Shares the calories of the day between protein, fat and carbs, from today on. The target for fibre stays as it was.
    func take(_ plan: MacroPlan) async {
        guard let store, let goals = day?.day.goals, let kcal = goals.kcal else { return }
        await attempt {
            _ = try await store.setGoals(plan.goals(kcal: kcal, fiber: goals.fiber))
            await readDay()
            play(.saved)
            notice = UndoNotice(String(localized: "Saved"))
        }
    }

    /// Sends the photo and puts it on the entry at once. `jpeg` comes from `CameraCaptureView` or `preparedPhoto()`.
    @discardableResult
    func setPhoto(_ jpeg: Data, of entry: DiaryEntry) async -> Bool {
        var photoID: String?
        let isSent = await attempt {
            let id = try await session.api.uploadPhoto(jpeg)
            if let image = UIImage(data: jpeg) { photos.remember(image, id: id) }
            photoID = id
        }
        guard isSent, let photoID else { return false }
        return await update(entry, EntryChange(photoID: .set(photoID)))
    }

    /// The AI has written it since the person last looked at the diary: its blue line appears slowly, once.
    func isNew(_ entry: DiaryEntry) -> Bool {
        guard entry.isByAI, let aiNewSince, let written = entry.createdAt else { return false }
        return written > aiNewSince
    }
    /// The marks have been shown.
    func sawNewEntries() {
        guard let since = aiNewSince, let latest = day?.day.entries.filter(isNew).compactMap(\.createdAt).max() else { return }
        aiNewSince = nil
        settings.aiSeenAt = max(since, latest)
    }

    /// The time zone of the iPhone, when its clock shows another time than the diary's. nil also after the person has hidden the offer for it.
    var offeredTimeZone: TimeZone? {
        let moment = clock.now()
        guard me != nil, phoneZone.secondsFromGMT(for: moment) != clock.timeZone.secondsFromGMT(for: moment),
              settings.hiddenTimeZone != phoneZone.identifier else { return nil }
        return phoneZone
    }
    /// Moves the diary to the time of the iPhone: from now on its days begin and end by it.
    func useTimeZoneOfPhone() async {
        let isSaved = await attempt { _ = try await session.updateProfile(ProfileChange(timeZoneID: phoneZone.identifier)) }
        if isSaved { play(.saved) }
    }

    /// Asked when an empty day is on the screen. Without an answer nothing is offered.
    func checkAIConnections() async {
        if let connections = try? await session.api.connections() { hasAIConnection = !connections.isEmpty }
    }
}
